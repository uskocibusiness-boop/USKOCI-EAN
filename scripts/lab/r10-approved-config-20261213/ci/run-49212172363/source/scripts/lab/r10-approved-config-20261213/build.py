#!/usr/bin/env python3
"""Render the approved R53/O10 configuration; never apply it or invent attestation."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sha = lambda data: hashlib.sha256(data).hexdigest()
# DRAFT_NOT_QUALIFIED until the real successor797 source contract is harvested.
LEGAL_CONSENT_EXECUTION = {
    "schemaVersion": 1, "adapterVersion": "R53_LEGAL_CONSENT_CLOSED_V1",
    "dataset": "LEGAL_CONSENT_CLOSED", "dataClass": "LEGAL_CONSENT", "action": "DELETE",
    "trigger": "CONFIRMED_ACCOUNT_CLOSED", "calendarYears": 3, "calendarZone": "UTC",
}
CONFIG_ROUTINES = {
    "private.audit_marketplace(uuid,text,text,uuid,integer,jsonb)",
    "private.closure_binding_v5()", "private.closure_erasure_binding_v5()",
    "private.data_export_dataset_catalog()", "private.data_export_policy_binding()",
    "private.data_export_projection_sha_v5()", "private.retention_ai_source_ready()",
    "private.retention_execution_binding()", "private.retention_need_binding()",
    "private.retention_legal_consent_binding()", "public.rpc_request_data_export(text)",
}


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def verify_inputs():
    policy_bytes = (HERE / "approved-policy-input.json").read_bytes()
    contract_bytes = (HERE / "source-contract.json").read_bytes()
    policy = json.loads(policy_bytes)
    contract = json.loads(contract_bytes)
    assert policy["execution"]["legalConsent"] == LEGAL_CONSENT_EXECUTION
    # No old797 contract or fabricated helper pin may render this draft. The
    # current ten-routine c8 contract intentionally fails until a real native
    # successor harvest supplies all eleven complete metadata entries.
    if len(contract["routines"]) != len(CONFIG_ROUTINES) or {r["signature"] for r in contract["routines"]} != CONFIG_ROUTINES:
        raise ValueError("R10_CONFIG_DRAFT_REQUIRES_LEGAL_CONSENT_SOURCE_CONTRACT")
    archive = (ROOT / policy["authority"]["archivePath"]).read_bytes()
    assert sha(archive) == policy["authority"]["archiveSha256"]
    with zipfile.ZipFile(ROOT / policy["authority"]["archivePath"]) as z:
        publication = json.loads((ROOT / "scripts/lab/legal-r53-20261213/lab-publication-metadata.json").read_text())
        for document in policy["documents"]:
            source = next(row for row in publication["documents"] if row["id"] == document["id"])
            for key in ("documentKind", "versionLabel", "contentSha256", "publicUrl"):
                assert source[key] == document[key]
            assert sha(z.read(source["archivePath"])) == document["contentSha256"]
    seed = (ROOT / policy["referenceSeed"]["path"]).read_bytes()
    assert sha(seed) == policy["referenceSeed"]["sha256"]
    classes = json.loads(re.search(rb"expected_rows CONSTANT jsonb := '(.*?)'::jsonb", seed, re.S).group(1))
    assert classes == [dict(code=r["code"], description=r["description"], required=True, active=True) for r in policy["rules"]]
    assert len(classes) == 15
    assert sha((ROOT / contract["artifact"]).read_bytes()) == contract["artifactSha256"]
    assert contract["runtimeSourceCommit"] == policy["sourceCommit"]
    assert (contract["applicationRoutines"], contract["applicationRelations"]) == (797, 170)
    assert contract["projectionSha256"] == policy["execution"]["export"]["projectionSha256"]
    assert len(contract["datasetCatalog"]) == 78 and len(contract["routines"]) == 11
    assert sorted(r["code"] for r in policy["rules"]) == sorted({r["dataClass"] for r in contract["datasetCatalog"]})
    assert sorted(r["code"] for r in policy["rules"]) == sorted(r["data_class"] for r in contract["closureCatalog"])
    assert sum(len(r["relations"]) for r in contract["closureCatalog"]) == 127
    for r in policy["rules"]:
        assert 2 <= len(r["retentionPeriodText"]) <= 500
        assert 10 <= len(r["purpose"]) <= 1000
    return policy, contract, classes, sha(policy_bytes), sha(contract_bytes)


def render():
    policy, contract, classes, input_sha, contract_sha = verify_inputs()
    payload = {"policy": policy, "source": contract, "classes": classes, "inputSha256": input_sha}
    declarations = """DECLARE
 input CONSTANT jsonb := $r10_input$%s$r10_input$::jsonb;
 p jsonb := input->'policy'; s jsonb := input->'source';
 item jsonb; actual jsonb; metadata jsonb; policy_row private.retention_policy_sets;
 before_state jsonb; after_state jsonb; inventory_before jsonb;
 retention jsonb; delivery jsonb; privacy jsonb;
 audit_detail jsonb; observed_count bigint;
""" % compact(payload)
    target = """
 IF current_user IS DISTINCT FROM 'postgres' OR current_database() IS DISTINCT FROM 'postgres'
 OR current_setting('server_version_num')::integer/10000<>17
 OR to_regclass('uskoci_lab.environment_marker') IS NULL
 THEN RAISE EXCEPTION 'R10_CONFIG_WRONG_TARGET'; END IF;
 IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
  WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'R10_CONFIG_WRONG_TARGET'; END IF;
"""
    source_guard = """
 IF (SELECT count(*) FROM pg_proc f JOIN pg_namespace n ON n.oid=f.pronamespace
  WHERE n.nspname IN ('public','private','rls_private'))<>797
 OR (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p','v','m','S','f'))<>170
 THEN RAISE EXCEPTION 'R10_CONFIG_SOURCE_CENSUS_DRIFT'; END IF;
 IF (SELECT encode(extensions.digest(convert_to(string_agg(n.nspname||'.'||f.proname||':'||md5(f.prosrc),E'\\n'
  ORDER BY n.nspname||'.'||f.proname||':'||md5(f.prosrc)),'UTF8'),'sha256'),'hex')
  FROM pg_proc f JOIN pg_namespace n ON n.oid=f.pronamespace
  WHERE n.nspname IN ('public','private','rls_private')) IS DISTINCT FROM s->>'bodyCensusSha256'
 THEN RAISE EXCEPTION 'R10_CONFIG_BODY_CENSUS_DRIFT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(s->'routines') LOOP
  SELECT jsonb_build_object('signature',item->>'signature',
   'identityArguments',pg_get_function_identity_arguments(f.oid),
   'definitionSha256',encode(extensions.digest(convert_to(pg_get_functiondef(f.oid),'UTF8'),'sha256'),'hex'),
   'bodyMd5',md5(f.prosrc),'owner',pg_get_userbyid(f.proowner),
   'securityDefiner',f.prosecdef,'strict',f.proisstrict,'volatility',f.provolatile,
   'language',l.lanname,'config',to_jsonb(f.proconfig),'aclText',f.proacl::text)
   INTO actual FROM pg_proc f JOIN pg_language l ON l.oid=f.prolang
   WHERE f.oid=to_regprocedure(item->>'signature');
  IF actual IS DISTINCT FROM item THEN RAISE EXCEPTION 'R10_CONFIG_FUNCTION_METADATA_DRIFT' USING DETAIL=item->>'signature'; END IF;
 END LOOP;
 IF private.data_export_projection_sha_v5() IS DISTINCT FROM s->>'projectionSha256'
 OR private.data_export_dataset_catalog() IS DISTINCT FROM s->'datasetCatalog'
 OR (SELECT jsonb_agg(to_jsonb(c) ORDER BY data_class) FROM private.closure_dataset_catalog_v5 c)
   IS DISTINCT FROM s->'closureCatalog'
 THEN RAISE EXCEPTION 'R10_CONFIG_CATALOG_DRIFT'; END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR EXISTS(SELECT 1 FROM private.closure_source_v5)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
 THEN RAISE EXCEPTION 'R10_CONFIG_SOURCE_ATTESTATION_MUST_REMAIN_UNBOUND'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(p->'documents') LOOP
  IF NOT EXISTS(SELECT 1 FROM private.legal_document_versions d
    WHERE d.id=(item->>'id')::uuid AND d.document_kind=item->>'documentKind'
    AND d.version_label=item->>'versionLabel' AND d.content_sha256=item->>'contentSha256'
    AND d.public_url=item->>'publicUrl' AND d.is_active AND d.retired_at IS NULL
    AND d.published_at<=statement_timestamp() AND d.effective_at<=statement_timestamp())
  THEN RAISE EXCEPTION 'R10_CONFIG_APPROVED_LEGAL_SOURCE_REQUIRED'; END IF;
 END LOOP;
 IF (SELECT count(*) FROM private.legal_document_versions WHERE is_active AND retired_at IS NULL)<>2
 THEN RAISE EXCEPTION 'R10_CONFIG_LEGAL_ACTIVE_SET_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid='private.retention_data_classes'::regclass
   AND c.relkind='r' AND NOT c.relispartition AND c.relrowsecurity AND c.relforcerowsecurity
   AND pg_get_userbyid(c.relowner)='postgres' AND c.relacl::text='{postgres=arwdDxtm/postgres}')
 OR EXISTS(SELECT 1 FROM pg_inherits WHERE inhparent='private.retention_data_classes'::regclass
   OR inhrelid='private.retention_data_classes'::regclass)
 OR EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='private.retention_data_classes'::regclass AND NOT tgisinternal)
 OR (SELECT array_agg(attname::text||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text ORDER BY attnum)
   FROM pg_attribute WHERE attrelid='private.retention_data_classes'::regclass AND attnum>0 AND NOT attisdropped)
   IS DISTINCT FROM ARRAY['code:text:true','description:text:true','required:boolean:true','active:boolean:true','updated_at:timestamp with time zone:true']::text[]
 THEN RAISE EXCEPTION 'R10_CONFIG_REFERENCE_TABLE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM private.retention_data_classes)
 AND (SELECT jsonb_agg(to_jsonb(c)-'updated_at' ORDER BY code) FROM private.retention_data_classes c)
   IS DISTINCT FROM input->'classes'
 THEN RAISE EXCEPTION 'R10_CONFIG_REFERENCE_INVENTORY_DRIFT'; END IF;
"""
    unused_guard = """
 -- This SELECT runs after all execution locks. In the mutators the transaction
 -- explicitly uses READ COMMITTED, so prior completed requests are visible.
 IF EXISTS(SELECT 1 FROM public.data_export_requests)
 OR EXISTS(SELECT 1 FROM private.data_export_artifacts)
 OR EXISTS(SELECT 1 FROM private.retention_jobs)
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5)
 THEN RAISE EXCEPTION 'R10_CONFIG_ALREADY_USED_REQUIRES_SUCCESSOR'; END IF;
"""
    empty_guard = """
 IF EXISTS(SELECT 1 FROM private.retention_policy_sets)
 OR EXISTS(SELECT 1 FROM private.retention_policy_rules)
 OR private.data_export_policy_binding() IS NOT NULL
 OR private.retention_execution_binding() IS NOT NULL OR private.retention_need_binding() IS NOT NULL
 OR private.retention_legal_consent_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'R10_CONFIG_EMPTY_POLICY_REQUIRED'; END IF;
"""
    locks = """
 LOCK TABLE private.retention_policy_sets,private.retention_policy_rules,private.retention_data_classes IN SHARE ROW EXCLUSIVE MODE;
 LOCK TABLE private.legal_document_versions,private.closure_source_v5,private.closure_erasure_source_v5,
   private.processor_provider_inventory,private.processor_map_sets,private.closure_dataset_catalog_v5 IN SHARE MODE;
 LOCK TABLE private.retention_jobs,private.data_export_artifacts,private.closure_executions_v5 IN SHARE ROW EXCLUSIVE MODE;
"""
    before = """
 SELECT jsonb_build_object(
  'legal',(SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY id),'[]'::jsonb) FROM private.legal_document_versions d),
  'acceptanceCount',(SELECT count(*) FROM public.account_legal_acceptance_events),
  'providers',(SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY code),'[]'::jsonb) FROM private.processor_provider_inventory d),
  'processorMaps',(SELECT coalesce(jsonb_agg(to_jsonb(d) ORDER BY id),'[]'::jsonb) FROM private.processor_map_sets d),
  'sourceRows',(SELECT count(*) FROM private.closure_source_v5),
  'erasureRows',(SELECT count(*) FROM private.closure_erasure_source_v5)
 ) INTO before_state;
 SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY code),'[]'::jsonb) INTO inventory_before FROM private.retention_data_classes c;
"""
    after = before.replace("INTO before_state", "INTO after_state").split(" SELECT coalesce(jsonb_agg(to_jsonb(c)")[0] + """
 IF after_state IS DISTINCT FROM before_state THEN RAISE EXCEPTION 'R10_CONFIG_UNRELATED_STATE_CHANGED'; END IF;
 IF inventory_before<>'[]'::jsonb AND inventory_before IS DISTINCT FROM
   (SELECT jsonb_agg(to_jsonb(c) ORDER BY code) FROM private.retention_data_classes c)
 THEN RAISE EXCEPTION 'R10_CONFIG_EXISTING_REFERENCE_REWRITTEN'; END IF;
"""
    expected_execution = """
 SELECT value INTO privacy FROM jsonb_array_elements(p->'documents') WHERE value->>'documentKind'='PRIVACY';
 retention:=p->'execution'->'ai'||jsonb_build_object(
   'privacyDocumentId',privacy->>'id','privacyContentSha256',privacy->>'contentSha256',
   'needTerminal',p->'execution'->'needTerminal',
   'legalConsent',p->'execution'->'legalConsent');
 retention:=retention||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(retention::text,'UTF8'),'sha256'),'hex'));
 delivery:=p->'execution'->'export'||jsonb_build_object(
   'privacyDocumentId',privacy->>'id','privacyContentSha256',privacy->>'contentSha256',
   'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key')
    FROM jsonb_array_elements(s->'datasetCatalog') x));
 delivery:=delivery||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(delivery::text,'UTF8'),'sha256'),'hex'));
"""
    policy_exact = expected_execution + """
 SELECT * INTO policy_row FROM private.retention_policy_sets WHERE id=(p->>'policyId')::uuid;
 IF NOT FOUND OR (SELECT count(*) FROM private.retention_policy_sets)<>1
 OR policy_row.policy_version IS DISTINCT FROM p->>'policyVersion'
 OR policy_row.counsel_reference IS DISTINCT FROM p->>'counselReference'
 OR policy_row.export_delivery IS DISTINCT FROM delivery
 OR policy_row.retention_execution IS DISTINCT FROM retention
 OR policy_row.account_closure_execution IS NOT NULL
 OR policy_row.effective_at>statement_timestamp() OR policy_row.published_at>statement_timestamp()
 OR (SELECT count(*) FROM private.retention_policy_rules)<>15
 OR (SELECT count(*) FROM private.retention_data_classes)<>15
 THEN RAISE EXCEPTION 'R10_CONFIG_POLICY_DRIFT'; END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(p->'rules') LOOP
  IF NOT EXISTS(SELECT 1 FROM private.retention_policy_rules r
   WHERE r.policy_id=policy_row.id AND r.data_class=item->>'code'
   AND r.purpose=item->>'purpose' AND r.retention_period_text=item->>'retentionPeriodText'
   AND r.deletion_trigger=item->>'deletionTrigger' AND r.exception_rule=item->>'exceptionRule'
   AND r.legal_basis_reference=item->>'legalBasisReference')
  THEN RAISE EXCEPTION 'R10_CONFIG_RULE_DRIFT'; END IF;
 END LOOP;
"""
    active = """
 IF policy_row.retired_at IS NOT NULL
 OR private.data_export_policy_binding() IS NULL OR private.retention_execution_binding() IS NULL
 OR private.retention_need_binding() IS NULL OR private.retention_legal_consent_binding() IS NULL
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'R10_CONFIG_BINDING_STATE_DRIFT'; END IF;
"""
    audit_publish_detail = "jsonb_build_object('policyVersion',p->>'policyVersion','inputSha256',input->>'inputSha256','sourceCommit',p->>'sourceCommit','coveredDataClasses',15,'sourceAttested',false)"
    audit_assert = f"""
 audit_detail:={audit_publish_detail};
 IF (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id=policy_row.id AND event_type='RETENTION_POLICY_PUBLISHED')<>1
 OR NOT EXISTS(SELECT 1 FROM private.marketplace_audit_log WHERE entity_id=policy_row.id
   AND event_type='RETENTION_POLICY_PUBLISHED' AND entity_type='SYSTEM' AND actor_user_id IS NULL
   AND entity_version IS NULL AND detail=audit_detail)
 THEN RAISE EXCEPTION 'R10_CONFIG_PUBLICATION_AUDIT_MISSING'; END IF;
"""
    insert = expected_execution + f"""
 IF inventory_before='[]'::jsonb THEN
  INSERT INTO private.retention_data_classes(code,description,required,active,updated_at)
  SELECT x->>'code',x->>'description',true,true,statement_timestamp() FROM jsonb_array_elements(input->'classes') x;
 END IF;
 INSERT INTO private.retention_policy_sets(id,policy_version,counsel_reference,effective_at,published_at,export_delivery,retention_execution)
 VALUES((p->>'policyId')::uuid,p->>'policyVersion',p->>'counselReference',statement_timestamp(),statement_timestamp(),delivery,retention);
 INSERT INTO private.retention_policy_rules(policy_id,data_class,purpose,retention_period_text,deletion_trigger,exception_rule,legal_basis_reference)
 SELECT (p->>'policyId')::uuid,x->>'code',x->>'purpose',x->>'retentionPeriodText',x->>'deletionTrigger',x->>'exceptionRule',x->>'legalBasisReference'
 FROM jsonb_array_elements(p->'rules') x;
 PERFORM private.audit_marketplace(NULL,'RETENTION_POLICY_PUBLISHED','SYSTEM',(p->>'policyId')::uuid,NULL,{audit_publish_detail});
"""
    retire = """
 UPDATE private.retention_policy_sets SET retired_at=clock_timestamp() WHERE id=policy_row.id AND retired_at IS NULL;
 GET DIAGNOSTICS observed_count=ROW_COUNT;
 IF observed_count<>1 THEN RAISE EXCEPTION 'R10_CONFIG_RETIREMENT_STATE_DRIFT'; END IF;
 audit_detail:=jsonb_build_object('policyVersion',p->>'policyVersion','inputSha256',input->>'inputSha256',
  'reason','UNUSED_CONFIGURATION_RETIRED','sourceAttested',false);
 PERFORM private.audit_marketplace(NULL,'RETENTION_POLICY_RETIRED_UNUSED','SYSTEM',policy_row.id,NULL,audit_detail);
 IF (SELECT count(*) FROM private.marketplace_audit_log WHERE entity_id=policy_row.id AND event_type='RETENTION_POLICY_RETIRED_UNUSED')<>1
 OR NOT EXISTS(SELECT 1 FROM private.marketplace_audit_log WHERE entity_id=policy_row.id
   AND event_type='RETENTION_POLICY_RETIRED_UNUSED' AND entity_type='SYSTEM' AND actor_user_id IS NULL
   AND entity_version IS NULL AND detail=audit_detail)
 THEN RAISE EXCEPTION 'R10_CONFIG_RETIREMENT_AUDIT_MISSING'; END IF;
 IF private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
 OR private.retention_need_binding() IS NOT NULL OR private.retention_legal_consent_binding() IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'R10_CONFIG_RETIREMENT_BINDING_DRIFT'; END IF;
"""
    observed = """SELECT jsonb_build_object(
 'scope','R10_APPROVED_CONFIGURATION_ONLY','observedAt',clock_timestamp(),
 'transactionIsolation',current_setting('transaction_isolation'),
 'transactionReadOnly',current_setting('transaction_read_only'),
 'classCount',(SELECT count(*) FROM private.retention_data_classes),
 'policyCount',(SELECT count(*) FROM private.retention_policy_sets),
 'ruleCount',(SELECT count(*) FROM private.retention_policy_rules),
 'activePolicies',(SELECT count(*) FROM private.retention_policy_sets WHERE retired_at IS NULL),
 'sourceReady',private.retention_ai_source_ready(),
 'exportBinding',private.data_export_policy_binding() IS NOT NULL,
 'aiBinding',private.retention_execution_binding() IS NOT NULL,
 'needBinding',private.retention_need_binding() IS NOT NULL,
 'legalConsentBinding',private.retention_legal_consent_binding() IS NOT NULL,
 'legacyClosureBinding',private.closure_binding_v5() IS NOT NULL,
 'erasureBinding',private.closure_erasure_binding_v5() IS NOT NULL,
 'sourceAttestations',(SELECT count(*) FROM private.closure_source_v5),
 'erasureAttestations',(SELECT count(*) FROM private.closure_erasure_source_v5),
 'processorMapSets',(SELECT count(*) FROM private.processor_map_sets),
 'legalAcceptances',(SELECT count(*) FROM public.account_legal_acceptance_events)
) AS readback;
"""
    header = f"-- Generated from approved R53/O-09/O-10 input and exact native source {policy['sourceCommit']}; not applied.\n"
    settings = "SET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\n"
    def wrap(body, read_only=False):
        tx = "BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n" if read_only else "BEGIN ISOLATION LEVEL READ COMMITTED;\n"
        return header + tx + settings + "DO $r10_config$\n" + declarations + "BEGIN\n" + body + "END $r10_config$;\n" + observed + ("ROLLBACK;\n" if read_only else "COMMIT;\n")
    isolation_guard = " IF current_setting('transaction_isolation') IS DISTINCT FROM 'read committed' THEN RAISE EXCEPTION 'R10_CONFIG_READ_COMMITTED_REQUIRED'; END IF;\n"
    files = {
      "preflight.sql": wrap(target + source_guard + empty_guard + unused_guard, True),
      "forward.review.sql": wrap(target + isolation_guard + locks + " LOCK TABLE public.data_export_requests IN SHARE ROW EXCLUSIVE MODE;\n" + source_guard + empty_guard + unused_guard + before + insert + source_guard + policy_exact + active + audit_assert + after),
      "readback.sql": wrap(target + source_guard + policy_exact + active + audit_assert, True),
      "retire-unused.review.sql": wrap(target + isolation_guard + locks + " -- Direct AX also waits for prior SELECT readers before unused-state validation.\n LOCK TABLE public.data_export_requests IN ACCESS EXCLUSIVE MODE;\n" + source_guard + policy_exact + active + audit_assert + unused_guard + before + retire + source_guard + policy_exact + after),
    }
    manifest = {
      "schemaVersion":"USKOCI_R10_APPROVED_CONFIG_MANIFEST_V1",
      "status":"SOURCE_CANDIDATE_NOT_HOSTED_APPLIED",
      "sourceCommit":policy["sourceCommit"], "configurationBaseCommit":policy["configurationBaseCommit"],
      "targetProjectRef":policy["projectRef"], "policyId":policy["policyId"],
      "inputSha256":input_sha, "sourceContractSha256":contract_sha,
      "builderSha256":sha(Path(__file__).read_bytes()),
      "files":{name:sha(content.encode()) for name,content in files.items()},
      "counts":{"classes":15,"rules":15,"exportDatasets":78,"closureRelations":127,"routines":797,"relations":170},
      "boundary":{"newFunctions":0,"newTables":0,"newCron":0,"processorFactsCreated":0,"legalAcceptancesCreated":0,
       "sourceAttestationsCreated":0,"legacyClosureBinding":None,"sourceReadiness":False,
       "retirementIsolation":"READ COMMITTED","retirementExportRequestLock":"ACCESS EXCLUSIVE",
       "existingCanonicalClassTimestampsPreserved":True},
      "limitations":policy["limitations"]
    }
    files["manifest.json"] = json.dumps(manifest,ensure_ascii=False,indent=2)+"\n"
    return files


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args()
    files=render()
    for name, content in files.items():
        path=HERE/name
        if args.check:
            if not path.exists() or path.read_bytes()!=content.encode():
                raise SystemExit('GENERATED_SOURCE_DRIFT: '+name)
        else:
            path.write_bytes(content.encode())
    print(('Verified' if args.check else 'Rendered')+' R10 approved configuration: '+str(len(files))+' generated files')


if __name__=='__main__':
    main()
