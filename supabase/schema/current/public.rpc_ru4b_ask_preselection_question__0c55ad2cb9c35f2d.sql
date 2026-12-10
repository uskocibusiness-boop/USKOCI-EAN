CREATE OR REPLACE FUNCTION public.rpc_ru4b_ask_preselection_question(p_need_id uuid, p_expected_revision integer, p_question_text text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare
  v_uid uuid:=auth.uid();
  v_need public.needs%rowtype;
  v_text text:=btrim(coalesce(p_question_text,''));
  v_floor text;
  v_fp text;
  v_semantic text;
  v_existing private.preselection_qa_commands%rowtype;
  v_question_id uuid;
  v_result jsonb;
begin
  if v_uid is null then raise exception 'AUTH_REQUIRED' using errcode='P0001'; end if;
  if p_request_id is null then raise exception 'REQUEST_ID_REQUIRED' using errcode='P0001'; end if;
  if v_text='' then raise exception 'QUESTION_REQUIRED' using errcode='P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_uid::text || E'\n' || p_request_id::text,4412));
  v_semantic:=encode(extensions.digest(convert_to(jsonb_build_object(
    'command','RU4B_ASK','needId',p_need_id,'expectedRevision',p_expected_revision,'question',v_text
  )::text,'UTF8'),'sha256'),'hex');
  select * into v_existing from private.preselection_qa_commands where actor_account_id=v_uid and request_id=p_request_id;
  if found then
    if v_existing.command_type<>'ASK' or v_existing.semantic_hash<>v_semantic then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='P0001'; end if;
    return v_existing.result || jsonb_build_object('idempotentReplay',true);
  end if;
  select * into v_need from public.needs where id=p_need_id for share;
  if not found then raise exception 'NEED_NOT_FOUND' using errcode='P0001'; end if;
  if v_need.revision<>p_expected_revision then raise exception 'STALE_NEED_REVISION' using errcode='P0001'; end if;
  if v_need.status not in ('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_PUBLIC' using errcode='P0001'; end if;
  if v_need.requester_account_id=v_uid then raise exception 'REQUESTER_CANNOT_ASK_OWN_TASK' using errcode='P0001'; end if;
  if not exists(select 1 from public.app_profiles p where p.account_id=v_uid and p.kind='WORKER' and p.profile_status='ACTIVE') then
    raise exception 'ACTIVE_WORKER_REQUIRED' using errcode='P0001';
  end if;
  perform private.ru4b_assert_block_authority_ready(v_uid,v_need.requester_account_id);
  perform private.ru4b_assert_numeric_policy_v5(v_uid,'QUESTION',p_need_id,p_expected_revision,null,v_text);
  v_floor:=private.ru4b_public_floor_reason(v_text);
  if v_floor is not null then raise exception '%',v_floor using errcode='P0001'; end if;
  v_fp:=private.ru4b_content_fingerprint('QUESTION',p_need_id,p_expected_revision,null,v_text);
  if not private.ru4b_has_exact_policy_allow('QUESTION',p_need_id,p_expected_revision,null,v_fp) then
    raise exception 'PRESELECTION_QA_POLICY_NOT_READY' using errcode='P0001';
  end if;
  insert into private.preselection_qa_questions(need_id,need_revision,asker_account_id,question_text,question_fingerprint,created_at,updated_at)
  values(p_need_id,p_expected_revision,v_uid,v_text,v_fp,clock_timestamp(),clock_timestamp()) returning id into v_question_id;
  perform private.emit_event(
    v_need.requester_account_id,'REQUESTER','CLARIFICATION_CREATED','CLARIFICATION',v_question_id,1,
    'Novo pitanje o Zadatku','Uskočer je postavio anonimno pitanje o Zadatku.',
    'ru4b:clarification:'||v_question_id::text||':created','NORMAL',
    jsonb_build_object('needId',p_need_id,'needRevision',p_expected_revision,'questionId',v_question_id),null
  );
  v_result:=jsonb_build_object('ok',true,'questionId',v_question_id,'status','PENDING_ANSWER','needRevision',p_expected_revision,'idempotentReplay',false);
  insert into private.preselection_qa_commands(actor_account_id,request_id,command_type,semantic_hash,result)
  values(v_uid,p_request_id,'ASK',v_semantic,v_result);
  return v_result;
end;
$function$
