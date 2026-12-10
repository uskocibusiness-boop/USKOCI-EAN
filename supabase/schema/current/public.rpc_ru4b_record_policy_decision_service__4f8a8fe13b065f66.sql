CREATE OR REPLACE FUNCTION public.rpc_ru4b_record_policy_decision_service(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_content_fingerprint text, p_policy_bundle_id uuid, p_outcome text, p_safe_reason_codes text[], p_decision_source text, p_service_provenance jsonb)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
  select private.rpc_ru4b_record_policy_decision_service(
    p_subject_kind,p_need_id,p_need_revision,p_question_id,p_content_fingerprint,
    p_policy_bundle_id,p_outcome,p_safe_reason_codes,p_decision_source,p_service_provenance
  )
$function$
