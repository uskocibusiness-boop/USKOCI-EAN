-- LOCAL regression fixture only. This does not publish legal documents or
-- attest hosted readiness. NEED_PUBLIC is the exact approved 2,592,000-second
-- contract; no one-second substitute or shortened task lifetime is used.
-- The AI adapter is an explicit synthetic companion required by the existing
-- shared binding shape; these tests never promote its document or period.
INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,
 public_url,published_at,effective_at,is_active)
VALUES('00000000-0000-4000-8000-000000007901','PRIVACY','O10-LOCAL-FIXTURE',
 encode(extensions.digest('SYNTHETIC O10 REGRESSION; NOT A LEGAL DOCUMENT','sha256'),'hex'),
 'https://fixture.invalid/privacy',clock_timestamp()-interval '1 minute',clock_timestamp()-interval '1 minute',true);
INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
SELECT DISTINCT x->>'dataClass','Local current-catalog fixture, not policy publication',true,true,clock_timestamp()
FROM jsonb_array_elements(private.data_export_dataset_catalog()) x ON CONFLICT(code) DO NOTHING;
INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at)
VALUES('00000000-0000-4000-8000-000000007902','O10-LOCAL-FIXTURE','SYNTHETIC_NO_LEGAL_APPROVAL',clock_timestamp()-interval '1 minute');
INSERT INTO private.retention_policy_rules(policy_id,data_class,purpose,retention_period_text,
 deletion_trigger,exception_rule,legal_basis_reference)
SELECT '00000000-0000-4000-8000-000000007902',code,'Local source regression',
 CASE WHEN code='NEED_PUBLIC' THEN '2592000 seconds after observed server terminal transition'
 ELSE 'Explicit synthetic rule, not a published policy' END,
 'LOCAL_FIXTURE','EXISTING_SCOPED_HOLD','SYNTHETIC_NO_LEGAL_APPROVAL'
FROM private.retention_data_classes WHERE active AND required;
DO $fixture_policy$
DECLARE retention jsonb;delivery jsonb;privacy_sha text;
BEGIN
 SELECT content_sha256 INTO privacy_sha FROM private.legal_document_versions
  WHERE id='00000000-0000-4000-8000-000000007901';
 retention:=jsonb_build_object('schemaVersion',1,'adapterVersion','P3_AI_ABANDONED_UNBOUND_V1',
  'dataClass','AI_VOLATILE','dataset','AI_ABANDONED_UNBOUND','action','DELETE',
  'trigger','OBSERVED_ABANDONMENT','retentionSeconds',2592000,
  'privacyDocumentId','00000000-0000-4000-8000-000000007901','privacyContentSha256',privacy_sha,
  'needTerminal',jsonb_build_object('schemaVersion',1,'adapterVersion','O10_NEED_TERMINAL_UNAGREED_V1',
    'dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC','action','DELETE',
    'trigger','SERVER_TERMINAL_TRANSITION','retentionSeconds',2592000,
    'preciseLocationAction','PURPOSE_END','subject','NEVER_AGREED'));
 delivery:=jsonb_build_object('schemaVersion','USKOCI_EXPORT_DELIVERY_V2','projectionVersion','OWN_ACCOUNT_V5_20',
  'projectionSha256',private.data_export_projection_sha_v5(),
  'privacyDocumentId','00000000-0000-4000-8000-000000007901','privacyContentSha256',privacy_sha,
  'artifactLifetimeSeconds',604800,'snapshotLifetimeSeconds',604800,'downloadLifetimeSeconds',300,
  'cleanupMode','DELETE_EXPORT_COPY','snapshotCleanupMode','DELETE_TEMP_SNAPSHOT',
  'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key')
    FROM jsonb_array_elements(private.data_export_dataset_catalog()) x));
 UPDATE private.retention_policy_sets SET
  retention_execution=retention||jsonb_build_object('contentSha256',encode(extensions.digest(retention::text,'sha256'),'hex')),
  export_delivery=delivery||jsonb_build_object('contentSha256',encode(extensions.digest(delivery::text,'sha256'),'hex'))
 WHERE id='00000000-0000-4000-8000-000000007902';
 IF private.retention_need_binding() IS NULL OR private.retention_execution_binding() IS NULL
 OR private.data_export_policy_binding() IS NULL THEN
  RAISE EXCEPTION 'O10_REAL_BINDING_REJECTED_FIXTURE';
 END IF;
END $fixture_policy$;
