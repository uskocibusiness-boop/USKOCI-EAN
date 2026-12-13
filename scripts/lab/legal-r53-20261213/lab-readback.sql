-- Execute in a separate request after the publish/rollback transaction.
BEGIN TRANSACTION READ ONLY;
SET LOCAL statement_timeout = '30s';
SET LOCAL search_path = pg_catalog;
DO $r53_read_target$
BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
     OR current_setting('server_version_num')::integer / 10000 <> 17
     OR (SELECT count(*) FROM uskoci_lab.environment_marker) <> 1
     OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
    RAISE EXCEPTION 'LEGAL_R53_WRONG_LAB';
  END IF;
END;
$r53_read_target$;
SELECT jsonb_build_object(
  'scope', 'R53_AUTHORIZED_ISOLATED_LAB_PUBLICATION',
  'observedAt', clock_timestamp(),
  'projectRef', 'fvyqqudqvizjrxaflhex',
  'publicProdCommencementClaim', false,
  'documents', (SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY document_kind), '[]'::jsonb)
    FROM private.legal_document_versions d),
  'publicBundle', public.rpc_get_legal_bundle(),
  'acceptanceCount', (SELECT count(*) FROM public.account_legal_acceptance_events),
  'policySetCount', (SELECT count(*) FROM private.retention_policy_sets),
  'processorMapSetCount', (SELECT count(*) FROM private.processor_map_sets),
  'r10PolicyOrProcessorPublishedByThisCandidate', false
) AS result;
ROLLBACK;
