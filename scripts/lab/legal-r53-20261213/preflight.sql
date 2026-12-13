-- Read-only existing publication owner and configuration metadata.
-- No application/user rows, session secrets, policy publication or attestation.
BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout = '30s';
SET LOCAL search_path = pg_catalog;
SELECT jsonb_build_object(
  'scope', 'R53_PUBLICATION_METADATA_READ_ONLY',
  'observedAt', statement_timestamp(),
  'databaseUser', current_user,
  'postgresMajor', current_setting('server_version_num')::integer / 10000,
  'environmentMarkerRelationPresent', to_regclass('uskoci_lab.environment_marker') IS NOT NULL,
  'environmentMarkers', (SELECT coalesce(jsonb_agg(jsonb_build_object(
    'projectRef', project_ref, 'purpose', purpose) ORDER BY project_ref), '[]'::jsonb)
    FROM uskoci_lab.environment_marker),
  'columns', (SELECT jsonb_agg(jsonb_build_object('name', a.attname,
    'type', format_type(a.atttypid, a.atttypmod), 'notNull', a.attnotnull) ORDER BY a.attnum)
    FROM pg_attribute a WHERE a.attrelid = 'private.legal_document_versions'::regclass
      AND a.attnum > 0 AND NOT a.attisdropped),
  'constraints', (SELECT jsonb_agg(jsonb_build_object('name', c.conname,
    'definition', pg_get_constraintdef(c.oid)) ORDER BY c.conname)
    FROM pg_constraint c WHERE c.conrelid = 'private.legal_document_versions'::regclass),
  'relation', (SELECT jsonb_build_object('owner', pg_get_userbyid(c.relowner),
    'rls', c.relrowsecurity, 'forcedRls', c.relforcerowsecurity, 'acl', c.relacl)
    FROM pg_class c WHERE c.oid = 'private.legal_document_versions'::regclass),
  'routines', (SELECT jsonb_agg(jsonb_build_object('signature', x.signature,
    'bodyMd5', md5(p.prosrc), 'owner', pg_get_userbyid(p.proowner),
    'securityDefiner', p.prosecdef, 'strict', p.proisstrict,
    'volatility', p.provolatile, 'language', l.lanname, 'config', p.proconfig,
    'acl', (SELECT jsonb_agg(a::text ORDER BY a::text) FROM unnest(p.proacl) a))
      ORDER BY x.signature)
    FROM unnest(ARRAY['public.rpc_get_legal_bundle()',
      'public.rpc_accept_legal_bundle(text)',
      'public.rpc_accept_reviewed_legal_bundle(text,text,text)',
      'private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)']) x(signature)
    JOIN pg_proc p ON p.oid = to_regprocedure(x.signature)
    JOIN pg_language l ON l.oid = p.prolang),
  'acceptanceCount', (SELECT count(*) FROM public.account_legal_acceptance_events),
  'policySetCount', (SELECT count(*) FROM private.retention_policy_sets),
  'processorMapSetCount', (SELECT count(*) FROM private.processor_map_sets),
  'existingDocuments', (SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY d.document_kind, d.version_label), '[]'::jsonb)
    FROM private.legal_document_versions d),
  'publicBundle', public.rpc_get_legal_bundle(),
  'mutationPerformed', false,
  'sourceRecoveryIsActivation', false
) AS result;
ROLLBACK;
