CREATE OR REPLACE FUNCTION private.rpc_ru4b_record_materiality_decision_service(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_identity text; v_id uuid;
begin
  if p_materiality not in ('NON_MATERIAL','MATERIAL') then raise exception 'RU4B_MATERIALITY_INVALID' using errcode='P0001'; end if;
  v_identity:=encode(extensions.digest(convert_to(jsonb_build_object(
    'questionId',p_question_id,'needId',p_need_id,'needRevision',p_need_revision,
    'answerFingerprint',p_answer_fingerprint,'materiality',p_materiality,'source',p_decision_source
  )::text,'UTF8'),'sha256'),'hex');
  select id into v_id from private.preselection_qa_materiality_decisions where decision_identity=v_identity;
  if found then return v_id; end if;
  insert into private.preselection_qa_materiality_decisions(
    question_id,need_id,need_revision,answer_fingerprint,materiality,decision_source,service_provenance,decision_identity
  ) values (p_question_id,p_need_id,p_need_revision,p_answer_fingerprint,p_materiality,p_decision_source,coalesce(p_service_provenance,'{}'::jsonb),v_identity)
  returning id into v_id;
  return v_id;
end;
$function$
