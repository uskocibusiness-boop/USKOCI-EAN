-- 09.12.2026 — ROOT MASTER tačka 31 (nasleđena jezička pravila): taxonomy_risk_triage_v1 zadržava stvarnu
-- bezbednosnu kontrolu (tabela risk pravila BLOCKED/REVIEW_REQUIRED, ispravnost unosa) i strukturnu zabranu
-- sveobuhvatnih čvorova (Ostalo/Razno/Bilo šta). Hardkodovana lista „nejasnih“ naziva (digitalne/kućne/zanatske
-- usluge, fizički poslovi, ručni rad, klima, nameštaj) uklonjena: nejasnoću procenjuje Gemini (V2 akcije).
BEGIN;
DO $pre$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure)) IS DISTINCT FROM '43422a711aeaca57d4b78e3d55b3333a' THEN RAISE EXCEPTION 'RISK_TRIAGE_PREIMAGE_MISMATCH'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION private.taxonomy_risk_triage_v1(p_label text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
DECLARE v_key text;
BEGIN
 v_key:=private.taxonomy_normalize_v1(p_label);
 -- Screening is not semantic classification or proof of safety. Apply the
 -- enabled server rules before ambiguity checks so broad or single-word
 -- labels cannot hide a regulated/prohibited meaning behind CLARIFY.
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_risk_rules
            WHERE enabled AND decision='BLOCKED' AND v_key ~ pattern)
 THEN RETURN 'BLOCKED'; END IF;
 IF EXISTS (SELECT 1 FROM private.work_taxonomy_risk_rules
            WHERE enabled AND decision='REVIEW_REQUIRED' AND v_key ~ pattern)
 THEN RETURN 'REVIEW_REQUIRED'; END IF;
 IF p_label IS NULL OR char_length(btrim(p_label)) NOT BETWEEN 3 AND 120
    OR p_label ~ '[<>{}\\]' OR p_label ~ '[[:cntrl:]]'
    OR v_key IS NULL OR char_length(v_key)<3 OR v_key !~ '^[[:alnum:]]'
    OR v_key !~ '[[:alpha:]]' THEN
   RETURN 'NEEDS_CLARIFICATION';
 END IF;
 -- ROOT MASTER 09.12.2026 (tačka 31): safety is the enabled risk-rule table and input validity above; whether a
 -- name is too vague is Gemini's semantic decision (NEEDS_CLARIFICATION/AMBIGUOUS), not a hardcoded word list.
 -- Only a catch-all node stays structurally refused: the catalog has no Ostalo/Razno/anything bucket.
 IF v_key ~ '(^|[[:space:]])(ostalo|drugo|razno|sve|svasta)($|[[:space:]])' OR v_key IN ('bilo sta','bilo sto')
 THEN RETURN 'NEEDS_CLARIFICATION'; END IF;
 -- Natural noun phrases (3D stampa, casovi engleskog, setnja pasa) must not
 -- depend on the first word being in a small Serbian action-verb allowlist.
 -- Existing model semantic/safety review and owner-signed Save are still
 -- required. A candidate result grants no competence or catalog authority.
 RETURN 'LOW_RISK_CANDIDATE';
END
$function$;
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure)) IS DISTINCT FROM 'a6736188c3d61a12bb47df00b969d0e1' THEN RAISE EXCEPTION 'RISK_TRIAGE_POSTIMAGE_MISMATCH'; END IF;
END $post$;
COMMIT;
