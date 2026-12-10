CREATE OR REPLACE FUNCTION public.rpc_check_preselection_qa_limits_service(p_actor_account_id uuid, p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n public.needs;question private.preselection_qa_questions;reason text;
begin
 select * into n from public.needs where id=p_need_id for share;
 if not found then raise exception 'NEED_NOT_FOUND' using errcode='42501';end if;
 if n.revision is distinct from p_need_revision then raise exception 'STALE_NEED_REVISION' using errcode='P0001';end if;
 if n.status not in('PUBLISHED','SELECTION') then raise exception 'NEED_NOT_PUBLIC' using errcode='P0001';end if;
 if p_subject_kind='QUESTION' then
  if n.requester_account_id=p_actor_account_id then raise exception 'REQUESTER_CANNOT_ASK_OWN_TASK' using errcode='42501';end if;
  if not exists(select 1 from public.app_profiles where account_id=p_actor_account_id and kind='WORKER' and profile_status='ACTIVE') then raise exception 'ACTIVE_WORKER_REQUIRED' using errcode='42501';end if;
  perform private.ru4b_assert_block_authority_ready(p_actor_account_id,n.requester_account_id);
 elsif p_subject_kind='ANSWER' then
  if n.requester_account_id is distinct from p_actor_account_id then raise exception 'NOT_NEED_OWNER' using errcode='42501';end if;
  select * into question from private.preselection_qa_questions where id=p_question_id and need_id=n.id and need_revision=n.revision;
  if not found then raise exception 'QUESTION_NOT_FOUND' using errcode='42501';end if;
  if question.status in('IGNORED','REPORTED') then raise exception 'QUESTION_NOT_ANSWERABLE' using errcode='P0001';end if;
  perform private.ru4b_assert_block_authority_ready(question.asker_account_id,p_actor_account_id);
 else raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 perform private.ru4b_assert_numeric_policy_v5(p_actor_account_id,p_subject_kind,p_need_id,p_need_revision,p_question_id,p_text);
 reason:=private.ru4b_public_floor_reason(btrim(coalesce(p_text,'')));
 if reason is not null then raise exception '%',reason using errcode='P0001';end if;
 return jsonb_build_object('accountId',p_actor_account_id,'needId',p_need_id,'needRevision',p_need_revision,'subjectKind',p_subject_kind,'questionId',p_question_id,
  'textSha256',encode(extensions.digest(convert_to(btrim(p_text),'UTF8'),'sha256'),'hex'),'ready',true,'policyVersion','V5_QA_LIMITS_1','authoritative',true);
end $function$
