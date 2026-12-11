-- SYNTHETIC TRANSACTION-ONLY POLICY. Caller owns BEGIN and final ROLLBACK.
-- These are test values, not approved retention periods or published documents.
-- No acceptance event or durable source/erasure certificate is created.
INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,published_at,effective_at,is_active,created_at)
VALUES('00000000-0000-4000-8000-00000000fc01','PRIVACY','SYNTHETIC-ROLLBACK-20261211',
 encode(extensions.digest(convert_to('SYNTHETIC ROLLBACK ONLY; NO LEGAL APPROVAL','UTF8'),'sha256'),'hex'),
 'https://qualification.invalid/privacy',statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute',true,statement_timestamp());
INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
SELECT DISTINCT x->>'dataClass','Synthetic validator fixture; no approved policy',true,true,statement_timestamp()
FROM jsonb_array_elements(private.data_export_dataset_catalog()) x ON CONFLICT(code) DO NOTHING;
INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at)
VALUES('00000000-0000-4000-8000-00000000fc02','SYNTHETIC-ROLLBACK-20261211','SYNTHETIC_ROLLBACK_NO_LEGAL_APPROVAL',
 statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute');
INSERT INTO private.retention_policy_rules(id,policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference,created_at)
SELECT gen_random_uuid(),'00000000-0000-4000-8000-00000000fc02',code,'Synthetic validator exercise','TEST ONLY; NO APPROVED PERIOD',
 'TEST ONLY','TEST ONLY','SYNTHETIC_NO_LEGAL_APPROVAL',statement_timestamp()
FROM private.retention_data_classes WHERE active AND required;
CREATE TEMP TABLE final_policy_probe(original_delivery jsonb NOT NULL);
INSERT INTO final_policy_probe
SELECT jsonb_build_object('schemaVersion','USKOCI_EXPORT_DELIVERY_V2','projectionVersion','OWN_ACCOUNT_V5_19',
 'projectionSha256',private.data_export_projection_sha_v5(),'privacyDocumentId','00000000-0000-4000-8000-00000000fc01',
 'privacyContentSha256',(SELECT content_sha256 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'),
 'artifactLifetimeSeconds',600,'snapshotLifetimeSeconds',300,'downloadLifetimeSeconds',60,
 'cleanupMode','DELETE_EXPORT_COPY','snapshotCleanupMode','DELETE_TEMP_SNAPSHOT',
 'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key')
 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x));
UPDATE private.retention_policy_sets SET export_delivery=p.original_delivery||jsonb_build_object('contentSha256',
 encode(extensions.digest(convert_to(p.original_delivery::text,'UTF8'),'sha256'),'hex')) FROM final_policy_probe p
WHERE id='00000000-0000-4000-8000-00000000fc02';

-- VALIDATOR_ASSERTIONS: same native policy fixture is consumed by local tests.
CREATE FUNCTION pg_temp.assert_export_binding(delivery jsonb,expected boolean,label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE payload jsonb:=delivery-'contentSha256';b jsonb;
BEGIN
 UPDATE private.retention_policy_sets SET export_delivery=payload||jsonb_build_object('contentSha256',
  encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex')) WHERE id='00000000-0000-4000-8000-00000000fc02';
 b:=private.data_export_policy_binding();
 IF (b IS NOT NULL) IS DISTINCT FROM expected THEN RAISE EXCEPTION 'FINAL_EXPORT_VALIDATOR: %',label;END IF;
END $f$;
DO $policy_controls$ DECLARE good jsonb:=(SELECT original_delivery FROM final_policy_probe);bad jsonb; n integer;
BEGIN
 n:=jsonb_array_length(good->'datasets');
 IF n<>jsonb_array_length(private.data_export_dataset_catalog()) OR n<1 THEN RAISE EXCEPTION 'FINAL_CATALOG_EMPTY_OR_MISMATCHED';END IF;
 PERFORM pg_temp.assert_export_binding(good,true,'complete current catalog');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets}',(good->'datasets')-0),false,'missing dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets,0}',good#>'{datasets,1}'),false,'duplicate dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{datasets,0,key}','"notInCatalog"'),false,'unknown dataset');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{projectionSha256}',to_jsonb(repeat('0',64))),false,'stale projection');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{privacyContentSha256}',to_jsonb(repeat('0',64))),false,'wrong privacy hash');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{artifactLifetimeSeconds}','604801'),false,'artifact beyond bound');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{downloadLifetimeSeconds}','601'),false,'download outlives artifact');
 PERFORM pg_temp.assert_export_binding(jsonb_set(good,'{cleanupMode}','"KEEP_EXPORT_COPY"'),false,'cleanup contract');
 SELECT jsonb_set(good,'{datasets}',jsonb_agg(CASE WHEN x->>'key'='ownGroupMedia' THEN jsonb_set(x,'{fields}',(x->'fields')-'bytesIncluded') ELSE x END ORDER BY x->>'key'))
 INTO bad FROM jsonb_array_elements(good->'datasets') x;
 PERFORM pg_temp.assert_export_binding(bad,false,'group media bytesIncluded declaration required');
 SELECT jsonb_set(good,'{datasets}',jsonb_agg(CASE WHEN x->>'key'='ownGroupMedia' THEN jsonb_set(x,'{fields}',(x->'fields')||'"storage_path"'::jsonb) ELSE x END ORDER BY x->>'key'))
 INTO bad FROM jsonb_array_elements(good->'datasets') x;
 PERFORM pg_temp.assert_export_binding(bad,false,'private Storage field rejected');
 PERFORM pg_temp.assert_export_binding(good,true,'restore original complete policy');
 UPDATE private.retention_policy_sets SET export_delivery=jsonb_set(export_delivery,'{contentSha256}',to_jsonb(repeat('0',64))) WHERE id='00000000-0000-4000-8000-00000000fc02';
 IF private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'FINAL_POLICY_HASH_DRIFT_ACCEPTED';END IF;
 PERFORM pg_temp.assert_export_binding(good,true,'restore content hash');
 UPDATE private.legal_document_versions SET retired_at=statement_timestamp(),is_active=false WHERE id='00000000-0000-4000-8000-00000000fc01';
 PERFORM pg_temp.assert_export_binding(good,false,'retired document');
 UPDATE private.legal_document_versions SET retired_at=null,is_active=true WHERE id='00000000-0000-4000-8000-00000000fc01';
 PERFORM pg_temp.assert_export_binding(good,true,'restore synthetic document');
END $policy_controls$;
SAVEPOINT missing_rule;
DELETE FROM private.retention_policy_rules WHERE id=(SELECT id FROM private.retention_policy_rules WHERE policy_id='00000000-0000-4000-8000-00000000fc02' ORDER BY data_class LIMIT 1);
SELECT pg_temp.assert_export_binding((SELECT original_delivery FROM final_policy_probe),false,'missing class rule');
ROLLBACK TO SAVEPOINT missing_rule;
SELECT pg_temp.assert_export_binding((SELECT original_delivery FROM final_policy_probe),true,'all class rules restored');
