CREATE OR REPLACE FUNCTION public.rpc_ru4b_record_materiality_decision_service(p_question_id uuid, p_need_id uuid, p_need_revision integer, p_answer_fingerprint text, p_materiality text, p_decision_source text, p_service_provenance jsonb)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select private.rpc_ru4b_record_materiality_decision_service(
    p_question_id,p_need_id,p_need_revision,p_answer_fingerprint,
    p_materiality,p_decision_source,p_service_provenance
  )
$function$
