CREATE OR REPLACE FUNCTION public.rpc_read_preselection_qa_command(p_expected_user_id uuid, p_need_id uuid, p_client_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid();c private.preselection_qa_commands;q private.preselection_qa_questions;answer_text text;payload jsonb;fingerprint text;
begin
 if u is null or u is distinct from p_expected_user_id then raise exception 'AUTH_CONTEXT_CHANGED' using errcode='28000';end if;
 if p_need_id is null or p_client_request_id is null then raise exception 'QA_INPUT_INVALID' using errcode='22023';end if;
 select * into c from private.preselection_qa_commands where actor_account_id=u and request_id=p_client_request_id;
 if found then select * into q from private.preselection_qa_questions where id=(c.result->>'questionId')::uuid and need_id=p_need_id;end if;
 if c.actor_account_id is null or q.id is null then return jsonb_build_object('accountId',u,'needId',p_need_id,'clientRequestId',p_client_request_id,'found',false,'command',null,'authoritative',true);end if;
 if c.command_type='ASK' then
  fingerprint:=encode(extensions.digest(convert_to(q.question_text,'UTF8'),'sha256'),'hex');
  payload:=jsonb_build_object('questionId',q.id,'status','PENDING_ANSWER','needRevision',q.need_revision,'idempotentReplay',true);
 elsif c.command_type='ANSWER' then
  select a.answer_text into answer_text from private.preselection_qa_answer_versions a where a.question_id=q.id and a.answer_version=(c.result->>'answerVersion')::integer and a.answered_by_account_id=u;
  if not found then raise exception 'QA_RECEIPT_UNAVAILABLE' using errcode='55000';end if;
  fingerprint:=encode(extensions.digest(convert_to(answer_text,'UTF8'),'sha256'),'hex');
  payload:=jsonb_build_object('questionId',q.id,'status','ANSWERED_PUBLIC','answerVersion',c.result->'answerVersion','edited',c.result->'edited','idempotentReplay',true);
 elsif c.command_type='DISPOSITION' and c.result->>'status' in('IGNORED','REPORTED') then
  payload:=jsonb_build_object('questionId',q.id,'status',c.result->>'status','idempotentReplay',true);
 else raise exception 'QA_RECEIPT_UNAVAILABLE' using errcode='55000';end if;
 return jsonb_build_object('accountId',u,'needId',p_need_id,'clientRequestId',p_client_request_id,'found',true,'authoritative',true,
 'command',jsonb_build_object('type',c.command_type,'needRevision',q.need_revision,'textSha256',fingerprint,'receipt',payload));
end $function$
