CREATE OR REPLACE FUNCTION private.qa_ai_status(a uuid, nid uuid, k uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare c private.qa_ai_commands;
begin
 select * into c from private.qa_ai_commands where account_id=a and client_request_id=k;
 if found and c.need_id<>nid then raise exception 'IDEMPOTENCY_KEY_REUSED' using errcode='22023';end if;
 return jsonb_build_object('accountId',a,'needId',nid,'clientRequestId',k,'classificationId',c.id,'type',c.command_type,'needRevision',c.need_revision,
  'questionId',c.question_id,'textSha256',c.text_sha256,'state',coalesce(c.state,'ABSENT'),'outcome',c.outcome,'materiality',c.materiality,
  'safeReasonCodes',coalesce(c.safe_reason_codes,'{}'::text[]),'canCancel',c.id is null or c.state in('PROCESSING','READY'),
  'receipt',c.receipt,'authoritative',true);
end $function$
