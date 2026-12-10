-- Local candidate only. Do not apply to DEV before the integrated V2 qualification.
-- The previous definition classified words such as "sve" as ambiguous even inside
-- a specific capability. Gemini owns semantic clarity; this function only checks
-- technical label validity and the existing regulated/prohibited-work rules.
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure))
    IS DISTINCT FROM 'a6736188c3d61a12bb47df00b969d0e1' THEN
   RAISE EXCEPTION 'RISK_TRIAGE_PREIMAGE_MISMATCH';
 END IF;
END $pre$;

CREATE OR REPLACE FUNCTION private.taxonomy_risk_triage_v1(p_label text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_key text;
BEGIN
 v_key := private.taxonomy_normalize_v1(p_label);
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules
   WHERE enabled AND decision = 'BLOCKED' AND v_key ~ pattern
 ) THEN
   RETURN 'BLOCKED';
 END IF;
 IF EXISTS (
   SELECT 1 FROM private.work_taxonomy_risk_rules
   WHERE enabled AND decision = 'REVIEW_REQUIRED' AND v_key ~ pattern
 ) THEN
   RETURN 'REVIEW_REQUIRED';
 END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR v_key IS NULL OR char_length(v_key) < 3
    OR v_key !~ '^[[:alnum:]]' OR v_key !~ '[[:alpha:]]' THEN
   RETURN 'NEEDS_CLARIFICATION';
 END IF;
 RETURN 'LOW_RISK_CANDIDATE';
END
$function$;
COMMIT;
