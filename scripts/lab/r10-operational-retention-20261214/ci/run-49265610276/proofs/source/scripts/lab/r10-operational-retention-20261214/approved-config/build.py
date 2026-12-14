#!/usr/bin/env python3
"""Render the 850 R53 configuration from an actual native PG17 capture.

The frozen797 builder, inputs, outputs and proofs remain byte-identical. This
explicit deployment-generator successor imports its canonical authority validator
and pure helpers. It creates no runtime functions and never applies SQL.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
PARENT = HERE.parent
ROOT = HERE.parents[3]
FROZEN = PARENT.parent / "r10-approved-config-20261213"
FROZEN_BUILDER_SHA = "ddeac0d4887289742a8a54b23eddbbdc1f98493ceee84df602ecc875f1f1daa9"
FROZEN_INPUT_SHA = "d0758e41e338aec7b5fd1979c291537af9468703a3b2738e2370b831f2758010"
sha = lambda data: hashlib.sha256(data).hexdigest()
APP = {"public", "private", "rls_private"}
spec = importlib.util.spec_from_file_location("uskoci_frozen797_config", FROZEN / "build.py")
legacy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(legacy)
compact = legacy.compact
CONFIG_ROUTINES = legacy.CONFIG_ROUTINES | {
    "private.retention_agreement_binding()", "private.retention_upload_binding()",
    "private.retention_core_binding()", "private.retention_operational_binding(text)",
}
EXECUTION_ADAPTERS = json.loads(r'''{
  "agreementMessages": {
    "schemaVersion": 1,
    "adapterVersion": "R53_AGREEMENT_MESSAGES_COMPLETED_V1",
    "dataset": "AGREEMENT_MESSAGES",
    "dataClass": "AGREEMENT_MESSAGES",
    "action": "REDACT_CONTENT_AND_DELETE_MEDIA",
    "trigger": "CANONICAL_COMPLETED_AGREEMENT",
    "calendarYears": 1,
    "calendarZone": "UTC"
  },
  "unfinishedUpload": {
    "schemaVersion": 1,
    "adapterVersion": "R53_UNFINISHED_UPLOAD_V1",
    "dataset": "MEDIA_UPLOAD_UNFINISHED",
    "dataClass": "MEDIA_OBJECTS",
    "action": "DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT",
    "trigger": "SERVER_UPLOAD_ADMISSION",
    "retentionSeconds": 86400,
    "scope": "PROCESSING_STAGED_ONLY"
  },
  "agreementCore": {
    "schemaVersion": 1,
    "adapterVersion": "R53_AGREEMENT_CORE_COMPLETED_V1",
    "dataset": "AGREEMENT_CORE",
    "dataClass": "AGREEMENT_CORE",
    "action": "MINIMIZE_COMPLETED_PRESERVE_RECEIPTS",
    "trigger": "CANONICAL_COMPLETED_AGREEMENT",
    "calendarYears": 3,
    "calendarZone": "UTC"
  },
  "technicalLogs": {
    "schemaVersion": 1,
    "adapterVersion": "R53_TECHNICAL_LOGS_V1",
    "dataset": "TECHNICAL_LOGS_30D",
    "dataClass": "AUDIT_SECURITY_LOGS",
    "action": "DELETE_SETTLED_OPERATIONS",
    "trigger": "SERVER_EVENT_CREATED_AT",
    "scope": "SETTLED_EXPORT_RETENTION_EVENTS_ONLY",
    "retentionSeconds": 2592000
  },
  "notificationTechnical": {
    "schemaVersion": 1,
    "adapterVersion": "R53_NOTIFICATION_TECHNICAL_V1",
    "dataset": "NOTIFICATION_TECHNICAL_30D",
    "dataClass": "NOTIFICATION_DELIVERY",
    "action": "MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY",
    "trigger": "SERVER_EVENT_CREATED_AT",
    "scope": "PUSH_ONLY_TERMINAL_TRANSPORT",
    "retentionSeconds": 2592000
  },
  "securityLogs": {
    "schemaVersion": 1,
    "adapterVersion": "R53_SECURITY_ACCESS_LOGS_V1",
    "dataset": "SECURITY_LOGS_90D",
    "dataClass": "AUDIT_SECURITY_LOGS",
    "action": "DELETE_ACCESS_LOGS_PRESERVE_CASES",
    "trigger": "SERVER_EVENT_CREATED_AT",
    "scope": "OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY",
    "retentionSeconds": 7776000
  }
}''')


def require(condition, detail):
    if not condition:
        raise ValueError("R10_OPERATIONAL_CONFIG_INPUT_REJECTED: " + detail)


def verify_inputs(source_dir):
    # The original validator verifies the original ZIP/document bytes, canonical
    # 15 rules and seed, real797 archive and eleven original configuration pins.
    require(sha((FROZEN / "build.py").read_bytes()) == FROZEN_BUILDER_SHA, "frozen797 builder drift")
    require(sha((FROZEN / "approved-policy-input.json").read_bytes()) == FROZEN_INPUT_SHA, "frozen797 policy drift")
    prior, _, classes, _, _ = legacy.verify_inputs()
    adapters = json.loads((HERE / "execution-adapters.json").read_bytes())
    require(adapters == EXECUTION_ADAPTERS, "six exact successor adapters with unchanged approved periods")
    contract_bytes = (source_dir / "source-contract.json").read_bytes()
    contract = json.loads(contract_bytes)
    require(contract.get("schemaVersion") == "USKOCI_R10_OPERATIONAL_CONFIGURATION_SOURCE_CONTRACT_V1", "native850 contract schema")
    require(contract.get("nativeCaptureArtifact") == "native-source-capture.json", "bounded capture artifact")
    capture_bytes = (source_dir / "native-source-capture.json").read_bytes()
    require(sha(capture_bytes) == contract["nativeCaptureSha256"], "capture SHA256")
    captured = json.loads(capture_bytes)
    require(captured.get("schemaVersion") == "USKOCI_R10_OPERATIONAL_CONFIGURATION_NATIVE_CAPTURE_V1", "native capture schema")
    require(captured.get("scope") == "NATIVE_850_CONFIGURATION_INPUT_ONLY", "capture scope")
    native = captured["nativeProvenance"]
    require(native.get("schemaVersion") == "USKOCI_NATIVE_PG17_TRANSPORT_V1", "actual native transport")
    require(native.get("serverVersionNum", 0) // 10000 == 17, "actual native PG17")
    require(native.get("singlePersistentClient") is True and native.get("role") == "postgres"
            and native.get("roleIsSuperuser") is False, "single nonsuperuser native postgres client")
    require(native.get("backendPid") == native.get("clientBackendPid") and isinstance(native.get("backendPid"), int)
            and native["backendPid"] > 0, "actual persistent backend identity")
    source = contract["runtimeSourceCommit"]
    require(re.fullmatch(r"[0-9a-f]{40}", source) is not None
            and source == captured["sourceSha"] == native["sourceSha"], "exact native source identity")
    require(captured["boundaries"] == {"hostedCalls": 0, "policyActivation": False, "sourceAttestation": False,
            "fullNativeQualificationAsserted": False, "publicLaunchAsserted": False}, "capture boundaries")
    package_paths = [
        "scripts/lab/r10-unfinished-upload-20261214",
        "scripts/lab/r10-agreement-core-20261214",
        "scripts/lab/r10-operational-retention-20261214",
    ]
    reviews, packages, source_files = [], [], {}
    blob = lambda raw: hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
    for relative in package_paths:
        review_bytes = (ROOT / relative / "review-input.json").read_bytes()
        review = json.loads(review_bytes)
        require(review["packagePath"] == relative, "owned successor package path")
        reviews.append(review)
        packages.append({"packagePath": relative, "reviewSha256": sha(review_bytes), "reviewGitBlob": blob(review_bytes)})
        require(set(review["executionOrder"]) == set(review["sqlGitBlobs"]), "exact reviewed SQL order")
        for name in review["executionOrder"]:
            require(re.fullmatch(r"[a-z][a-z-]*\.sql", name) is not None, "bounded SQL filename")
            data = (ROOT / relative / name).read_bytes()
            require(blob(data) == review["sqlGitBlobs"][name], "reviewed SQL blob: " + relative + "/" + name)
            source_files[relative + "/" + name] = sha(data)
    require(len(source_files) == 18 and [r["postimage"]["applicationRoutines"] for r in reviews] == [827, 844, 850],
            "exact sequential827/844/850 source")
    require([r["postimage"]["sourceDigestRequiredSignatures"] for r in reviews] == [277, 305, 312],
            "complete source-digest admission")
    for index in (1, 2):
        require(reviews[index]["preimage"]["reviewInputGitBlob"] == packages[index - 1]["reviewGitBlob"]
                and reviews[index]["preimage"]["sqlGitBlobs"] == reviews[index - 1]["sqlGitBlobs"],
                "exact predecessor source chain")
    require(captured["reviewedPackages"] == packages and captured["reviewedSqlSha256"] == source_files,
            "captured exact review and SQL source bytes")
    qualified = reviews[0]["preimage"]["nativeQualification"]
    require(qualified["sourceSha"] == "deb8939ea8dd3b775572206c6c7ed0efa90854b5"
            and qualified["runId"] == 49232904780
            and qualified["status"] == "ISOLATED_AGREEMENT_CONTENT_CANDIDATE_SQL_HTTP_AUTH_PASS",
            "original qualified812 predecessor")
    require(captured["qualified812"] == {"sourceSha": qualified["sourceSha"], "runId": qualified["runId"],
            "sqlSha256": qualified["applicationSql"]["sha256"],
            "provenanceSha256": qualified["applicationProvenance"]["sha256"]},
            "captured original812 lineage")
    for key in ("applicationSql", "applicationProvenance"):
        entry = qualified[key]
        require(not Path(entry["path"]).is_absolute() and ".." not in Path(entry["path"]).parts,
                "owned archive source path")
        original = (ROOT / entry["path"]).read_bytes()
        require(sha(original) == entry["sha256"] and blob(original) == entry["gitBlob"],
                "exact archived812 source: " + key)
    metadata = captured["capture"]
    require(metadata["server_version_num"] == native["serverVersionNum"], "captured PG17 version")
    require(metadata["database_name"] == "postgres" and metadata["session_role"] == "postgres", "captured native role")
    require(metadata["transaction_read_only"] == "on" and metadata["normalization"]["search_path"] == "pg_catalog",
            "read-only native capture with pinned formatting")
    inventory = [r for r in metadata["catalog_sections"]["function_inventory"] if r["schema"] in APP]
    relations = [r for r in metadata["catalog_sections"]["application_relations"] if r["schema"] in APP]
    require((len(inventory), len(relations)) == (850, 170), "full850/170 native census")
    bodies = sorted(r["schema"] + "." + r["name"] + ":" + r["body_md5"] for r in inventory)
    require(bodies == captured["bodies"], "complete captured body inventory")
    require(contract["bodyCensusSha256"] == sha("\n".join(bodies).encode()), "body census hash")
    require((contract["applicationRoutines"], contract["applicationRelations"]) == (850, 170), "contract850/170 census")
    pins = contract["routines"]
    require(pins == captured["pins"] and len(pins) == 15 and {p["signature"] for p in pins} == CONFIG_ROUTINES,
            "fifteen complete native pins including all successor bindings")
    for pin in pins:
        name = pin["signature"].split("(", 1)[0]
        rows = [r for r in inventory if r["schema"] + "." + r["name"] == name and r["identity_arguments"] == pin["identityArguments"]]
        definitions = [r for r in metadata["function_definitions"] if r["schema"] + "." + r["name"] == name and r["identity_arguments"] == pin["identityArguments"]]
        require(len(rows) == len(definitions) == 1, "unique complete native pin: " + name)
        row = rows[0]
        require(sha(definitions[0]["definition"].encode()) == pin["definitionSha256"], "full definition pin: " + name)
        for left, right in {"bodyMd5": "body_md5", "owner": "owner", "securityDefiner": "security_definer",
                "strict": "strict", "volatility": "volatility", "language": "language", "config": "settings", "aclText": "acl"}.items():
            require(pin[left] == row[right], "native pin metadata: " + name + "/" + left)
    observed = captured["observed"]
    require(observed["sourceReady"] is False and observed["bindings"] == [None] * 12, "twelve logical binding results and source readiness false")
    require(all(observed[key] == 0 for key in ("policyRows", "ruleRows", "sourceRows", "erasureRows")), "empty configuration and source tables")
    require(contract["projectionSha256"] == observed["projection"] and re.fullmatch(r"[0-9a-f]{64}", observed["projection"]) is not None,
            "actual850 export projection")
    require(contract["datasetCatalog"] == observed["catalog"] and len(observed["catalog"]) == 78, "native export dataset catalog")
    require(contract["closureCatalog"] == observed["closureCatalog"] and len(observed["closureCatalog"]) == 15
            and sum(len(r["relations"]) for r in observed["closureCatalog"]) == 127, "native closure catalog")
    codes = sorted(r["code"] for r in prior["rules"])
    require(codes == sorted({r["dataClass"] for r in contract["datasetCatalog"]})
            == sorted(r["data_class"] for r in contract["closureCatalog"]), "unchanged canonical fifteen classes")
    require(contract["extraction"] == {"kind": "ACTUAL_NATIVE_PG17_CONFIGURATION_CAPTURE", "serverVersionNum": native["serverVersionNum"],
            "every850BodyMatchesReviewedSource": True, "all15PinsCaptured": True, "all12BindingsNull": True,
            "sourceReadiness": False, "sourceAttestationRows": 0, "erasureAttestationRows": 0,
            "qualifiedNativeRunNotInferred": True, "hostedCalls": 0}, "bounded native capture claims")
    policy = copy.deepcopy(prior)
    policy["schemaVersion"] = "USKOCI_R10_OPERATIONAL_APPROVED_CONFIGURATION_V1"
    policy["sourceCommit"] = source
    policy["configurationBaseCommit"] = source
    policy["execution"].update(copy.deepcopy(adapters))
    policy["execution"]["export"]["projectionSha256"] = contract["projectionSha256"]
    for implemented in ("AGREEMENT_MESSAGES", "AGREEMENT_CORE"):
        policy["unsupportedPeriodicClasses"].remove(implemented)
    policy["partialPeriodicCoverage"] = {
        "AGREEMENT_MESSAGES": "Canonical COMPLETED content only; groups require every Agreement completed and a terminal Need. No cancelled-period inference.",
        "AGREEMENT_CORE": "Three UTC calendar years from canonical COMPLETED; private terms and unnecessary copies minimized while justified receipts, ratings and shared purposes remain.",
        "MEDIA_OBJECTS": "Unfinished PROCESSING/STAGED uploads after86400 seconds and previously approved completed Agreement media. READY unattached media is outside this adapter.",
        "NOTIFICATION_DELIVERY": "Terminal PUSH transport only; minimal spent authorization identity remains. IN_APP business history is outside this technical subtype.",
        "AUDIT_SECURITY_LOGS": "Settled export/retention operations after30 days; operator read-access and block events after90 days. Pending work, evidence, cases and command recovery remain protected.",
    }
    policy["limitations"] = [
        "Actual native850 capture supplies exact source and export projection; the capture alone is not a completed runtime qualification or hosted application.",
        "Nine periodic datasets cover their named subtypes only. Remaining approved class obligations, cancelled Agreements and other media are not declared universally completed.",
        "The fifteen legal rules, R53 document bytes, policy identity and owner authority are unchanged. No public launch date or new legal acceptance is created.",
        "No provider/DPA/region fact, source attestation, readiness literal, legacy closure binding or Cron is created.",
        "Before hosted publication, verify the exact target source and qualification. Independent source and erasure attestations remain required.",
    ]
    policy_bytes = (json.dumps(policy, ensure_ascii=False, indent=2) + "\n").encode()
    return policy, contract, classes, sha(policy_bytes), sha(contract_bytes)


def render(source_dir):
    policy, contract, classes, input_sha, contract_sha = verify_inputs(source_dir)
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
  WHERE n.nspname IN ('public','private','rls_private'))<>850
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
 OR private.retention_legal_consent_binding() IS NOT NULL OR private.retention_agreement_binding() IS NOT NULL
 OR private.retention_upload_binding() IS NOT NULL OR private.retention_core_binding() IS NOT NULL
 OR private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL
 OR private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL
 OR private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL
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
   'legalConsent',p->'execution'->'legalConsent',
   'agreementMessages',p->'execution'->'agreementMessages',
   'unfinishedUpload',p->'execution'->'unfinishedUpload',
   'agreementCore',p->'execution'->'agreementCore',
   'technicalLogs',p->'execution'->'technicalLogs',
   'notificationTechnical',p->'execution'->'notificationTechnical',
   'securityLogs',p->'execution'->'securityLogs');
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
 OR private.retention_agreement_binding() IS NULL
 OR private.retention_upload_binding() IS NULL OR private.retention_core_binding() IS NULL
 OR private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NULL
 OR private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NULL
 OR private.retention_operational_binding('SECURITY_LOGS_90D') IS NULL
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
 OR private.retention_need_binding() IS NOT NULL OR private.retention_legal_consent_binding() IS NOT NULL OR private.retention_agreement_binding() IS NOT NULL
 OR private.retention_upload_binding() IS NOT NULL OR private.retention_core_binding() IS NOT NULL
 OR private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL
 OR private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL
 OR private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL
 OR private.closure_binding_v5() IS NOT NULL
 OR private.closure_erasure_binding_v5() IS NOT NULL OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'R10_CONFIG_RETIREMENT_BINDING_DRIFT'; END IF;
"""
    observed = """SELECT jsonb_build_object(
 'scope','R10_OPERATIONAL_APPROVED_CONFIGURATION_ONLY','observedAt',clock_timestamp(),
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
 'agreementMessagesBinding',private.retention_agreement_binding() IS NOT NULL,
 'unfinishedUploadBinding',private.retention_upload_binding() IS NOT NULL,
 'agreementCoreBinding',private.retention_core_binding() IS NOT NULL,
 'technicalLogsBinding',private.retention_operational_binding('TECHNICAL_LOGS_30D') IS NOT NULL,
 'notificationTechnicalBinding',private.retention_operational_binding('NOTIFICATION_TECHNICAL_30D') IS NOT NULL,
 'securityLogsBinding',private.retention_operational_binding('SECURITY_LOGS_90D') IS NOT NULL,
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
      "schemaVersion":"USKOCI_R10_OPERATIONAL_APPROVED_CONFIG_MANIFEST_V1",
      "status":"SOURCE_CANDIDATE_NOT_HOSTED_APPLIED",
      "sourceCommit":policy["sourceCommit"], "configurationBaseCommit":policy["configurationBaseCommit"],
      "targetProjectRef":policy["projectRef"], "policyId":policy["policyId"],
      "inputSha256":input_sha, "sourceContractSha256":contract_sha,
      "builderSha256":sha(Path(__file__).read_bytes()),
      "frozen797BuilderSha256":FROZEN_BUILDER_SHA,
      "frozen797InputSha256":FROZEN_INPUT_SHA,
      "nativeCaptureSha256":contract["nativeCaptureSha256"],
      "executionAdaptersSha256":sha((HERE/"execution-adapters.json").read_bytes()),
      "files":{name:sha(content.encode()) for name,content in files.items()},
      "counts":{"classes":15,"rules":15,"exportDatasets":78,"closureRelations":127,"routines":850,"relations":170,"configurationPins":15,"logicalBindings":12,"retentionDatasets":9},
      "boundary":{"newFunctions":0,"newTables":0,"newCron":0,"processorFactsCreated":0,"legalAcceptancesCreated":0,
       "sourceAttestationsCreated":0,"legacyClosureBinding":None,"sourceReadiness":False,
       "cancelledAgreementPeriodAdmitted":False,"fullNativeQualificationAsserted":False,
       "retirementIsolation":"READ COMMITTED","retirementExportRequestLock":"ACCESS EXCLUSIVE",
       "existingCanonicalClassTimestampsPreserved":True},
      "limitations":policy["limitations"]
    }
    files["approved-policy-input.json"] = json.dumps(policy,ensure_ascii=False,indent=2)+"\n"
    files["manifest.json"] = json.dumps(manifest,ensure_ascii=False,indent=2)+"\n"
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir", type=Path, required=True, help="Directory containing the actual native850 capture and contract")
    parser.add_argument("--output-dir", type=Path, required=True, help="Separate850 generated configuration directory")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    source_dir, output_dir = args.source_dir.resolve(), args.output_dir.resolve()
    require(output_dir != FROZEN.resolve() and FROZEN.resolve() not in output_dir.parents, "cannot write frozen797 configuration")
    files = render(source_dir)
    if not args.check:
        output_dir.mkdir(parents=True, exist_ok=True)
    for name, content in files.items():
        output = output_dir / name
        if args.check:
            require(output.exists() and output.read_bytes() == content.encode(), "generated source drift: " + name)
        else:
            output.write_bytes(content.encode())
    print(("Verified" if args.check else "Rendered") + " native-input850 configuration: " + str(len(files)) + " generated files; no SQL applied")


if __name__ == "__main__":
    main()
