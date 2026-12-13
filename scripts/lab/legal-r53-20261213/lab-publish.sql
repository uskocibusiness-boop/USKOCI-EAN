-- Authorized isolated-LAB R53 publication, not public PROD commencement.
-- The actual local event time is captured once in this transaction.
-- This candidate does not publish or attest any R10 processing policy.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
SET LOCAL search_path = pg_catalog;
DO $r53_lab_publish$
DECLARE
  input jsonb := $r53_lab_payload${"archiveSha256":"e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c","projectRef":"fvyqqudqvizjrxaflhex","labVersion":"1.0-R53-LAB","documents":[{"id":"444f4c6f-e248-5c2f-b11b-cd1f3a43f250","documentKind":"TERMS","sourceVersion":"1.0","versionLabel":"1.0-R53-LAB","contentSha256":"5df6cec657af16c806356807e74a82e8822d8829c06d9b4040068b08c0a2eb3a","publicUrl":"https://uskoci.rs/legal/uslovi-koriscenja","archivePath":"legal/uslovi-koriscenja.html"},{"id":"a05495fe-659b-54c8-86a8-f1907c2798c3","documentKind":"PRIVACY","sourceVersion":"1.0","versionLabel":"1.0-R53-LAB","contentSha256":"05cd9cd445a44815a9bf0c806e43250d07c393cd9aa6a18d3e6c256b3d044715","publicUrl":"https://uskoci.rs/legal/politika-privatnosti","archivePath":"legal/politika-privatnosti.html"}],"routines":[{"signature":"private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)","bodyMd5":"ef33e1d34afb1507071c47253a13c9b2","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"v","language":"sql","config":["search_path=pg_catalog"],"acl":["postgres=X/postgres"]},{"signature":"public.rpc_accept_legal_bundle(text)","bodyMd5":"774a7c76c8e9d8c608ce7d1124e5e8d8","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"v","language":"plpgsql","config":["search_path=pg_catalog"],"acl":["authenticated=X/postgres","postgres=X/postgres","service_role=X/postgres"]},{"signature":"public.rpc_accept_reviewed_legal_bundle(text,text,text)","bodyMd5":"3dbfb7877a6dcbf6c7b50af5b85e9644","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"v","language":"plpgsql","config":["search_path=pg_catalog"],"acl":["authenticated=X/postgres","postgres=X/postgres","service_role=X/postgres"]},{"signature":"public.rpc_get_legal_bundle()","bodyMd5":"713dfa6d1d40a33537a344efe71d35ba","owner":"postgres","securityDefiner":true,"strict":false,"volatility":"s","language":"plpgsql","config":["search_path=pg_catalog"],"acl":["anon=X/postgres","authenticated=X/postgres","postgres=X/postgres","service_role=X/postgres"]}]}$r53_lab_payload$::jsonb;
  document jsonb;
  routine jsonb;
  actual_routine jsonb;
  publication_time timestamptz;
  prior_count integer;
BEGIN
  -- This block only checks the already authorized isolated LAB. It does not
  -- create an exception to any R10 processing or source-attestation gate.
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
     OR current_setting('server_version_num')::integer / 10000 <> 17
     OR to_regclass('uskoci_lab.environment_marker') IS NULL THEN
    RAISE EXCEPTION 'LEGAL_R53_WRONG_LAB';
  END IF;
  IF (SELECT count(*) FROM uskoci_lab.environment_marker) <> 1
     OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref = 'fvyqqudqvizjrxaflhex'
         AND purpose = 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
    RAISE EXCEPTION 'LEGAL_R53_WRONG_LAB';
  END IF;
  LOCK TABLE private.legal_document_versions IN SHARE ROW EXCLUSIVE MODE;
  LOCK TABLE public.account_legal_acceptance_events,
    private.retention_policy_sets, private.processor_map_sets IN SHARE MODE;
  IF input->>'archiveSha256' IS DISTINCT FROM
       'e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c'
     OR input->>'projectRef' IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
     OR input->>'labVersion' IS DISTINCT FROM '1.0-R53-LAB'
     OR jsonb_typeof(input->'documents') IS DISTINCT FROM 'array'
     OR jsonb_typeof(input->'routines') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'LEGAL_R53_SOURCE_METADATA_INVALID';
  END IF;
  IF jsonb_array_length(input->'documents') <> 2
     OR (SELECT array_agg(value->>'documentKind' ORDER BY value->>'documentKind')
         FROM jsonb_array_elements(input->'documents'))
        IS DISTINCT FROM ARRAY['PRIVACY', 'TERMS']::text[]
     OR jsonb_array_length(input->'routines') <> 4 THEN
    RAISE EXCEPTION 'LEGAL_R53_SOURCE_METADATA_INVALID';
  END IF;
  FOR document IN SELECT value FROM jsonb_array_elements(input->'documents') LOOP
    IF document->>'versionLabel' IS DISTINCT FROM '1.0-R53-LAB'
       OR document->>'sourceVersion' IS DISTINCT FROM '1.0'
       OR (document->>'documentKind' = 'TERMS' AND
         (document->>'contentSha256' IS DISTINCT FROM '5df6cec657af16c806356807e74a82e8822d8829c06d9b4040068b08c0a2eb3a'
          OR document->>'publicUrl' IS DISTINCT FROM 'https://uskoci.rs/legal/uslovi-koriscenja'))
       OR (document->>'documentKind' = 'PRIVACY' AND
         (document->>'contentSha256' IS DISTINCT FROM '05cd9cd445a44815a9bf0c806e43250d07c393cd9aa6a18d3e6c256b3d044715'
          OR document->>'publicUrl' IS DISTINCT FROM 'https://uskoci.rs/legal/politika-privatnosti')) THEN
      RAISE EXCEPTION 'LEGAL_R53_DOCUMENT_METADATA_INVALID';
    END IF;
  END LOOP;
  IF NOT EXISTS (SELECT 1 FROM pg_class c
      WHERE c.oid = 'private.legal_document_versions'::regclass
        AND pg_get_userbyid(c.relowner) = 'postgres'
        AND c.relrowsecurity AND c.relforcerowsecurity
        AND (SELECT array_agg(a::text ORDER BY a::text) FROM unnest(c.relacl) a)
            = ARRAY['postgres=arwdDxtm/postgres']::text[])
     OR EXISTS (SELECT 1 FROM pg_trigger t
       WHERE t.tgrelid = 'private.legal_document_versions'::regclass
         AND NOT t.tgisinternal AND t.tgenabled <> 'D')
     OR (SELECT jsonb_agg(jsonb_build_array(a.attname, format_type(a.atttypid,a.atttypmod), a.attnotnull) ORDER BY a.attnum)
         FROM pg_attribute a WHERE a.attrelid = 'private.legal_document_versions'::regclass
           AND a.attnum > 0 AND NOT a.attisdropped)
       IS DISTINCT FROM '[
         ["id","uuid",true],["document_kind","text",true],["version_label","text",true],
         ["content_sha256","text",true],["public_url","text",true],
         ["published_at","timestamp with time zone",true],["effective_at","timestamp with time zone",true],
         ["retired_at","timestamp with time zone",false],["is_active","boolean",true],
         ["created_at","timestamp with time zone",true]]'::jsonb THEN
    RAISE EXCEPTION 'LEGAL_R53_REGISTRY_CONTRACT_CHANGED';
  END IF;
  FOR routine IN SELECT value FROM jsonb_array_elements(input->'routines') LOOP
    SELECT jsonb_build_object('signature', routine->>'signature',
      'bodyMd5', md5(p.prosrc), 'owner', pg_get_userbyid(p.proowner),
      'securityDefiner', p.prosecdef, 'strict', p.proisstrict,
      'volatility', p.provolatile, 'language', l.lanname, 'config', p.proconfig,
      'acl', (SELECT jsonb_agg(a::text ORDER BY a::text) FROM unnest(p.proacl) a))
      INTO actual_routine
      FROM pg_proc p JOIN pg_language l ON l.oid = p.prolang
      WHERE p.oid = to_regprocedure(routine->>'signature');
    IF actual_routine IS DISTINCT FROM routine THEN
      RAISE EXCEPTION 'LEGAL_R53_ROUTINE_PREIMAGE_CHANGED' USING DETAIL = routine->>'signature';
    END IF;
  END LOOP;

  IF EXISTS (SELECT 1 FROM private.retention_policy_sets)
     OR EXISTS (SELECT 1 FROM private.processor_map_sets) THEN
    RAISE EXCEPTION 'LEGAL_R53_POLICY_PREIMAGE_CHANGED';
  END IF;
  SELECT count(*) INTO prior_count FROM private.legal_document_versions;
  IF prior_count = 0 THEN
    IF EXISTS (SELECT 1 FROM public.account_legal_acceptance_events) THEN
      RAISE EXCEPTION 'LEGAL_R53_ACCEPTANCE_PREIMAGE_CHANGED';
    END IF;
    -- The timestamp denotes this LAB event. It is not the first website
    -- publication date, a legal opinion date, or the public PROD launch.
    publication_time := clock_timestamp();
    FOR document IN SELECT value FROM jsonb_array_elements(input->'documents') LOOP
      INSERT INTO private.legal_document_versions(id, document_kind, version_label,
        content_sha256, public_url, published_at, effective_at, retired_at, is_active, created_at)
      VALUES ((document->>'id')::uuid, document->>'documentKind', document->>'versionLabel',
        document->>'contentSha256', document->>'publicUrl', publication_time,
        publication_time, NULL, true, publication_time);
    END LOOP;
  ELSIF prior_count = 2 THEN
    -- A transport retry must preserve the original real publication time.
    SELECT min(published_at) INTO publication_time FROM private.legal_document_versions;
  ELSE
    RAISE EXCEPTION 'LEGAL_R53_DOCUMENT_PREIMAGE_CHANGED';
  END IF;
  IF publication_time IS NULL OR NOT isfinite(publication_time)
     OR publication_time > clock_timestamp()
     OR (SELECT count(*) FROM private.legal_document_versions d
         JOIN jsonb_array_elements(input->'documents') x ON d.id=(x->>'id')::uuid
         WHERE d.document_kind=x->>'documentKind' AND d.version_label=x->>'versionLabel'
           AND d.content_sha256=x->>'contentSha256' AND d.public_url=x->>'publicUrl'
           AND d.is_active AND d.retired_at IS NULL
           AND d.published_at=publication_time AND d.effective_at=publication_time
           AND d.created_at=publication_time) <> 2
     OR (SELECT count(*) FROM private.legal_document_versions) <> 2 THEN
    RAISE EXCEPTION 'LEGAL_R53_ACTIVE_PAIR_POSTIMAGE_MISMATCH';
  END IF;
  RAISE NOTICE 'LEGAL_R53_LAB_PUBLISHED: version=1.0-R53-LAB, timestamp=%, replay=%, public_prod=false',
    publication_time, prior_count=2;
END;
$r53_lab_publish$;
COMMIT;
-- Run lab-readback.sql as a separate request after COMMIT. The getter uses
-- statement_timestamp(), while this event correctly uses clock_timestamp().
