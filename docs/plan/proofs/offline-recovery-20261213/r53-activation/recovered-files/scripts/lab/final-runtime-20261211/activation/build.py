#!/usr/bin/env python3
"""Poveži postojeći R53 kandidat sa tehničkim inventarom; bez hosted izvršavanja."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
CANDIDATE = ROOT / 'legal-internal/retention-policy-candidate-20261130.json'
CLASSES = {
    'ACCOUNT_IDENTITY', 'PROFILE_DATA', 'AI_VOLATILE', 'NEED_PUBLIC',
    'NEED_SENSITIVE', 'RESPONSES_SELECTION', 'PRESELECTION_QA', 'AGREEMENT_CORE',
    'AGREEMENT_MESSAGES', 'AGREEMENT_REVIEWS', 'MEDIA_OBJECTS',
    'AUDIT_SECURITY_LOGS', 'LEGAL_CONSENT', 'COMMAND_LEDGERS', 'NOTIFICATION_DELIVERY',
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def literal(text):
    return "'" + text.replace("'", "''") + "'"


def value(document):
    return literal(json.dumps(document, ensure_ascii=False, separators=(',', ':'))) + '::jsonb'


def build():
    raw = CANDIDATE.read_bytes()
    candidate = json.loads(raw)
    capture_raw = (HERE / 'read-only-20261213.json').read_bytes()
    capture = json.loads(capture_raw)['data']
    rules = candidate['rules']
    require(len(rules) == 15 and {r['dataClass'] for r in rules} == CLASSES, 'KLASE_KANDIDATA_NISU_TACNE')
    require({r['data_class'] for r in capture['closureCatalog']} == CLASSES
            and {r['dataClass'] for r in capture['exportCatalog']} == CLASSES, 'KLASE_KATALOGA_SE_RAZLIKUJU')
    require(capture['classes'] == [] and capture['providers'] == [], 'PREIMAGE_NIJE_PRAZAN_INVENTAR')
    require(candidate['executionEnabled'] is False and all(r['numericRuleInferred'] is False for r in rules),
            'NEODOBRENO_IZVRSAVANJE_ILI_IZMISLJEN_ROK')
    approval = candidate['approvalSource']
    zip_path = ROOT / 'docs/plan/proofs/legal-r53-source-20261213/USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip'
    require(sha(zip_path.read_bytes()) == approval['r53ZipSha256'], 'R53_ZIP_HASH_DRIFT')
    with zipfile.ZipFile(zip_path) as archive:
        entries = [n for n in archive.namelist() if n.endswith(approval['privacyEntry'])]
        require(len(entries) == 1 and sha(archive.read(entries[0])) == approval['privacyContentSha256'],
                'R53_PRIVACY_HASH_DRIFT')
    classes = sorted(({
        'code': r['dataClass'],
        'description': r['technicalDescription'],
        'required': True, 'active': True,
    } for r in rules), key=lambda row: row['code'])
    class_codes = value(sorted(CLASSES))
    class_rows = value(classes)
    target = """DO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'R53_REFERENCE_WRONG_LAB'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='private.retention_data_classes'::regclass
   AND c.relkind='r' AND NOT c.relispartition AND c.relrowsecurity AND c.relforcerowsecurity
   AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text='{postgres=arwdDxtm/postgres}')
 OR EXISTS(SELECT 1 FROM pg_inherits WHERE inhparent='private.retention_data_classes'::regclass
   OR inhrelid='private.retention_data_classes'::regclass)
 OR EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='private.retention_data_classes'::regclass AND NOT tgisinternal)
 OR (SELECT array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text ORDER BY attnum)
   FROM pg_attribute WHERE attrelid='private.retention_data_classes'::regclass AND attnum>0 AND NOT attisdropped)
   IS DISTINCT FROM ARRAY['code:text:true','description:text:true','required:boolean:true','active:boolean:true','updated_at:timestamp with time zone:true']::text[]
 THEN RAISE EXCEPTION 'R53_REFERENCE_TABLE_CONTRACT_DRIFT'; END IF;
END $target$;
"""
    catalog = """DO $catalog$ BEGIN
 IF (SELECT jsonb_agg(data_class ORDER BY data_class) FROM private.closure_dataset_catalog_v5)
   IS DISTINCT FROM """ + class_codes + """
 OR (SELECT jsonb_agg(code ORDER BY code) FROM
   (SELECT DISTINCT x->>'dataClass' code FROM jsonb_array_elements(private.data_export_dataset_catalog()) x) classes)
   IS DISTINCT FROM """ + class_codes + """
 THEN RAISE EXCEPTION 'R53_REFERENCE_CLASS_CATALOG_DRIFT'; END IF;
END $catalog$;
"""
    closed = """DO $closed$ BEGIN
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets)
 OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'R53_REFERENCE_REQUIRES_UNBOUND_POLICY'; END IF;
END $closed$;
"""
    parity = """DO $parity$ BEGIN
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(r)-'updated_at' ORDER BY code) FROM private.retention_data_classes r)
   IS DISTINCT FROM """ + class_rows + """
 THEN RAISE EXCEPTION 'R53_REFERENCE_EXISTING_INVENTORY_DRIFT'; END IF;
END $parity$;
"""
    readback = """SELECT jsonb_build_object('scope','R53_TECHNICAL_CLASS_REFERENCE_ONLY',
 'observedAt',clock_timestamp(),
 'classes',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.retention_data_classes r),
 'legalDocumentRows',(SELECT count(*) FROM private.legal_document_versions),
 'policyRows',(SELECT count(*) FROM private.retention_policy_sets),
 'processorInventoryRows',(SELECT count(*) FROM private.processor_provider_inventory),
 'processorMapRows',(SELECT count(*) FROM private.processor_map_sets),
 'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
 'erasureSourceRows',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'source',private.closure_source_digest_v5(),'erasure',private.closure_erasure_program_digest_v5(),
 'projection',private.data_export_projection_sha_v5(),
 'sourceReady',private.retention_ai_source_ready(),'exportBinding',private.data_export_policy_binding(),
 'closureBinding',private.closure_binding_v5(),'erasureBinding',private.closure_erasure_binding_v5(),
 'retentionBinding',private.retention_execution_binding()) AS result;
"""
    prefix = "-- Generisano iz postojećeg kandidata; tehnički inventar nije odobrenje politike.\nBEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL statement_timeout='120s';\nSET LOCAL lock_timeout='5s';\n"
    locks = "LOCK TABLE private.retention_data_classes IN SHARE ROW EXCLUSIVE MODE;\nLOCK TABLE private.retention_policy_sets,private.retention_policy_rules IN SHARE MODE;\n"
    snapshot = """CREATE TEMP TABLE r53_reference_before ON COMMIT DROP AS SELECT
 private.closure_source_digest_v5() source,private.closure_erasure_program_digest_v5() erasure,
 private.data_export_projection_sha_v5() projection,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions r) legal,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory r) providers,
 (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets r) processor_maps;
"""
    unchanged = """DO $unchanged$ BEGIN
 IF EXISTS(SELECT 1 FROM r53_reference_before b WHERE b.source IS DISTINCT FROM private.closure_source_digest_v5()
 OR b.erasure IS DISTINCT FROM private.closure_erasure_program_digest_v5()
 OR b.projection IS DISTINCT FROM private.data_export_projection_sha_v5()
 OR b.legal IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions r)
 OR b.providers IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory r)
 OR b.processor_maps IS DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets r))
 THEN RAISE EXCEPTION 'R53_REFERENCE_UNRELATED_STATE_CHANGED'; END IF;
END $unchanged$;
"""
    insert = """INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
 SELECT j->>'code',j->>'description',(j->>'required')::boolean,(j->>'active')::boolean,statement_timestamp()
 FROM jsonb_array_elements(""" + class_rows + """) j
 WHERE NOT EXISTS(SELECT 1 FROM private.retention_data_classes);
DO $complete$ BEGIN
 IF (SELECT count(*) FROM private.retention_data_classes)<>15 THEN RAISE EXCEPTION 'R53_REFERENCE_INCOMPLETE'; END IF;
END $complete$;
"""
    files = {
        'reference-preflight.sql': prefix.replace('BEGIN;', 'BEGIN READ ONLY;') + target + catalog + closed + parity + readback + 'ROLLBACK;\n',
        'reference-forward.sql': prefix + target + locks + catalog + closed + parity + snapshot + insert + parity + closed + unchanged + readback + 'COMMIT;\n',
        'reference-rollback.sql': prefix + target + locks + catalog + closed + parity + snapshot + 'DELETE FROM private.retention_data_classes;\n' + closed + unchanged + readback + 'COMMIT;\n',
        'reference-readback.sql': prefix.replace('BEGIN;', 'BEGIN READ ONLY;') + target + catalog + parity + readback + 'ROLLBACK;\n',
    }
    # Read-only preview uses the same current catalog, never all fields of raw tables.
    # It cannot publish a policy or attest readiness, and rejects a changed projection.
    export_routine = next(r for r in capture['routines'] if r['signature'] == 'private.data_export_policy_binding()')
    delivery = {
        'schemaVersion': 'USKOCI_EXPORT_DELIVERY_V2', 'projectionVersion': 'OWN_ACCOUNT_V5_20',
        'projectionSha256': capture['exportProjectionSha256'],
        'privacyDocumentId': approval['labPrivacyId'], 'privacyContentSha256': approval['privacyContentSha256'],
        **{key: candidate['exportDelivery'][key] for key in
           ('artifactLifetimeSeconds', 'snapshotLifetimeSeconds', 'downloadLifetimeSeconds')},
        'cleanupMode': 'DELETE_EXPORT_COPY', 'snapshotCleanupMode': 'DELETE_TEMP_SNAPSHOT',
        'datasets': sorted(({'key': r['key'], 'mode': 'INCLUDE', 'fields': r['fields']}
                            for r in capture['exportCatalog']), key=lambda r: r['key']),
    }
    policy_rules = [{key: row[key] for key in ('dataClass', 'purpose', 'retentionPeriod', 'deletionTrigger', 'exceptionRule', 'legalBasis')}
                    for row in rules]
    require(all(len(r['purpose']) >= 10 for r in policy_rules), 'OPIS_SVRHE_PREKRATAK_ZA_POSTOJECI_RPC')
    reference = candidate['counselReference']
    require(isinstance(reference, str) and 3 <= len(reference) <= 500, 'IZVOR_STVARNOG_ODOBRENJA_NEDOSTAJE')
    preview = """DO $export$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM private.legal_document_versions
   WHERE id=""" + literal(approval['labPrivacyId']) + """::uuid AND document_kind='PRIVACY'
   AND content_sha256=""" + literal(approval['privacyContentSha256']) + """
   AND version_label='1.0-R53-LAB' AND is_active AND retired_at IS NULL
   AND published_at<=statement_timestamp() AND effective_at<=statement_timestamp())
 THEN RAISE EXCEPTION 'R53_EXPORT_PRIVACY_NOT_PUBLISHED'; END IF;
 IF private.data_export_projection_sha_v5() IS DISTINCT FROM """ + literal(capture['exportProjectionSha256']) + """
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.data_export_policy_binding()'::regprocedure)
   IS DISTINCT FROM """ + literal(export_routine['bodyMd5']) + """
 OR private.data_export_dataset_catalog() IS DISTINCT FROM """ + value(capture['exportCatalog']) + """
 THEN RAISE EXCEPTION 'R53_EXPORT_FINAL_PROJECTION_REVIEW_REQUIRED'; END IF;
END $export$;
WITH payload AS (SELECT """ + value(delivery) + """ document)
SELECT jsonb_build_object('scope','R53_EXISTING_POLICY_EXPORT_PREVIEW_ONLY',
 'observedAt',clock_timestamp(),'mutationPerformed',false,'executionActivated',false,
 'policyVersion',""" + literal(candidate['policyVersion']) + """,'counselReference',""" + literal(reference) + """,
 'effectiveAt',null,'effectiveAtRule','Stvarni clock_timestamp u zasebnoj budućoj LAB publish transakciji.',
 'rules',""" + value(policy_rules) + """,
 'exportDelivery',document||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(document::text,'UTF8'),'sha256'),'hex')),
 'retentionExecution',null,'accountClosureExecution',null,
 'publicationPrerequisite','Posle konačnog O10/media kohorta: ponovo očitati i pregledati katalog/projekciju i upareni Edge; ovo nije hosted publish nalog.') AS candidate
FROM payload;
"""
    files['export-preview.sql'] = prefix.replace('BEGIN;', 'BEGIN READ ONLY;') + target + catalog + preview + 'ROLLBACK;\n'
    # Existing predicate decomposition is reused only after exact source parity.
    # This changes a READ-ONLY observation literal, never the hosted function.
    historic_ready = next(r['definition'] for r in json.loads((HERE.parent / 'lab-preimage.json').read_text())['functions']
                          if r['signature'] == 'private.retention_ai_source_ready()')
    current_ready = next(r for r in capture['routines'] if r['signature'] == 'private.retention_ai_source_ready()')
    old_seal = '0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb'
    observed_seal = 'b58700102e1b52a95ab29ff912073d34d31f6cf16b37807f4f277ca8d9cbb31c'
    require(historic_ready.count(old_seal) == 1
            and historic_ready.replace(old_seal, observed_seal) == current_ready['definition'],
            'READINESS_DECOMPOSITION_NO_LONGER_EXACT')
    predicate_sql = (HERE.parent / 'readiness-predicates.sql').read_text()
    require(predicate_sql.count(old_seal) == 1, 'READINESS_OBSERVATION_LITERAL_DRIFT')
    predicate_sql = predicate_sql.replace(old_seal, observed_seal)
    predicate_guard = "DO $ready_identity$ BEGIN IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='private.retention_ai_source_ready()'::regprocedure) IS DISTINCT FROM " + literal(current_ready['bodyMd5']) + " THEN RAISE EXCEPTION 'R53_READINESS_OBSERVATION_DRIFT'; END IF; END $ready_identity$;\n"
    files['readiness-observation.sql'] = predicate_sql.replace('SET LOCAL search_path=pg_catalog;\n',
        'SET LOCAL search_path=pg_catalog;\n' + target + predicate_guard, 1)
    coverage = ',\n '.join('(' + literal(row['dataClass']) + ',' + literal(row['state']) + ')' for row in rules)
    files['../../../../legal-internal/retention-policy-candidate-coverage-20261130.sql'] = """-- Generisano iz postojećeg R53-povezanog kandidata; samo čitanje, bez aktivacije.
WITH candidate(code,state) AS (VALUES
 """ + coverage + """
), required AS (SELECT code FROM private.retention_data_classes WHERE active AND required)
SELECT (SELECT count(*) FROM required) AS required_count,
 (SELECT count(*) FROM candidate) AS candidate_count,
 (SELECT count(*) FROM candidate c JOIN required r USING(code)) AS covered_count,
 (SELECT count(*) FROM required r WHERE NOT EXISTS(SELECT 1 FROM candidate c WHERE c.code=r.code)) AS missing_count,
 (SELECT count(*) FROM candidate c WHERE NOT EXISTS(SELECT 1 FROM required r WHERE r.code=c.code)) AS extra_count,
 (SELECT count(*) FROM candidate WHERE state='OWNER_TEXT_CONFIRMED_TECHNICAL_MAPPING_PENDING') AS source_linked_count,
 false AS execution_enabled,
 (SELECT count(*) FROM required)=15 AS technical_inventory_complete;
"""
    manifest = {'schemaVersion': 'USKOCI_R53_RUNTIME_LINKAGE_PREPARATION_V1',
                'status': 'LOCAL_PREPARATION_NO_HOSTED_WRITE', 'projectRef': 'fvyqqudqvizjrxaflhex',
                'candidateSha256': sha(raw), 'readOnlyCaptureSha256': sha(capture_raw),
                'dataClasses': len(classes), 'exportDatasetsAtObservation': len(delivery['datasets']),
                'observedProjectionSha256': capture['exportProjectionSha256'],
                'policyActivated': False, 'processorInventoryChanged': False, 'sourceAttestationWritten': False,
                'files': {name: sha(body.encode()) for name, body in files.items()}}
    files['manifest.json'] = json.dumps(manifest, ensure_ascii=False, indent=2) + '\n'
    return files


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    for name, body in build().items():
        path = HERE / name
        if args.check:
            require(path.exists() and path.read_text() == body, 'GENERATOR_DRIFT: ' + name)
        else:
            path.write_text(body)
    print('R53_RUNTIME_LINKAGE_GENERATOR_PASS' if args.check else 'R53_RUNTIME_LINKAGE_GENERATED_NO_EXECUTION')
