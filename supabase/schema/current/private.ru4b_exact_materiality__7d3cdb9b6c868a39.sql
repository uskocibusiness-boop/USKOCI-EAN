CREATE OR REPLACE FUNCTION private.ru4b_exact_materiality(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select d.materiality
  from private.preselection_qa_materiality_decisions d
  where d.question_id=p_question_id
    and d.need_id=p_need_id
    and d.need_revision=p_need_revision
    and d.answer_fingerprint=p_answer_fingerprint
 and (d.decision_source<>'GEMINI_QA_V5' or exists(select 1 from private.qa_ai_commands c where c.materiality_decision_id=d.id and c.state in('READY','REJECTED','COMMITTED')
  and c.source_hash=(private.qa_ai_source(c.need_id,c.need_revision,c.question_id)->>'sourceHash')))
 
  order by d.created_at desc, d.id desc
  limit 1
$function$
