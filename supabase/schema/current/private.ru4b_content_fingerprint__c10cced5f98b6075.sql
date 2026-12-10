CREATE OR REPLACE FUNCTION private.ru4b_content_fingerprint(p_subject_kind text, p_need_id uuid, p_need_revision integer, p_question_id uuid, p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
  select encode(
    extensions.digest(
      convert_to(
        jsonb_build_object(
          'schema','PRESELECTION_QA_CONTENT_V1',
          'subjectKind',p_subject_kind,
          'needId',p_need_id,
          'needRevision',p_need_revision,
          'questionId',p_question_id,
          'text',btrim(p_text)
        )::text,
        'UTF8'
      ),
      'sha256'
    ),
    'hex'
  )
$function$
