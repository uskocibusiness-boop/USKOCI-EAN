"""Compose the captured LAB runtime, never execute it or contact a database.

Requires pglast 7.x. AST-selected complete statements, pinned source inputs,
native metadata preimages, and an exact reverse keep source-only experiments
out of the installer. Run core before runtime-config-20261211; reverse that
order for rollback. A digest here is an integrity observation, not an R10 GO.
"""
from __future__ import annotations

import importlib.util
import json
import re
from hashlib import md5, sha256
from pathlib import Path

from pglast import parse_sql, split
from pglast.ast import CreateFunctionStmt, TransactionStmt

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
INPUTS = {
    "scripts/lab/runtime-20261211/lab-preimages.json": "5d0aec445c2ea703efde153ff4bd3b63c4b19744be79dfe8d5cf6576b0e7bfb9",
    "scripts/lab/runtime-20261211/erasure-preimage.json": "b582e5063772e6f6f9e9cf1c48e139fadd339be6df54de5fcfd808788bac8280",
    "scripts/lab/runtime-20261211/native-installed-readback.json": "0d27a54f4a487310c66f3e185c33d24e9daff10e4c784929a7974951c951a123",
    "scripts/lab/runtime-20261211/resolved-erasure-program.sql": "03470696f55324c8f8fecf8adde7e62569bbf257dfcd4cc677e4019e71a0ae59",
    "scripts/lab/runtime-20261211/behavioral-probe.sql": "3ebea19711f9b3771a9e05345e9be929fc1e3036017fc6fdc81a49da0a9b5edd",
    "scripts/lab/runtime-20261211/fixture-native-schema.json": "70f60cda8778ffebeed40f7f3f45a9598f0c41bedc1435260bd52776432652a5",
    "scripts/lab/build_ai01_last_service_rollback_probe.py": "9ae39272d4783fd87a29237772a1432777263e834a48f9c37dd1fd919a146b30",
    "scripts/lab/runtime-20261211/resolved-taxonomy-validator.sql": "3d17b29b7effb7e95f22d69124a22cd2c57e0c253c5936f082538a4ccbf640a3",
    "scripts/lab/runtime-20261211/resolved-pin-location-writer.sql": "cd8218adbb6684c915a72ec73c10e06d3efa4b855dca5e38bfe73be4869ffba5",
    "scripts/sql/worker_last_service_signed_withdrawal_20261211.candidate.sql": "5a388b82bc21aae80981e2624a9423eca6a76d1eebc087690648e1bffc9c2ccc",
    "supabase/migrations/20261211010000_need_confirmed_pin_event.sql": "8b9dad978385b7bb09f6edd168829e3e12e94625cac8714dd480feba401185f6",
    "scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql": "889a584c07c787925f60f26333ac9fe99d9d2a35c6482a7dbabaea87209165a8",
    "scripts/sql/ai04_pin_privacy_20261211.candidate.sql": "7f8dc70d0ba53171ab58106bc090a4debe8443bfcbede550f1e26d71f1ce0acd",
}
NEW_FUNCTIONS = {
    "private.ai_pin_guard_review": ("private.ai_pin_guard_review()", "{postgres=X/postgres}"),
    "public.rpc_get_ai_confirmed_pin_state": ("public.rpc_get_ai_confirmed_pin_state(uuid)", "{postgres=X/postgres,authenticated=X/postgres}"),
    "public.rpc_ai_store_confirmed_pin_result_service": ("public.rpc_ai_store_confirmed_pin_result_service(uuid,uuid,text,text,text,boolean,text,boolean,text)", "{postgres=X/postgres,service_role=X/postgres}"),
    "public.rpc_ai_confirmed_pin_context_service": ("public.rpc_ai_confirmed_pin_context_service(uuid,uuid,text)", "{postgres=X/postgres,service_role=X/postgres}"),
    "public.rpc_ai_complete_confirmed_pin_event_service": ("public.rpc_ai_complete_confirmed_pin_event_service(uuid,uuid,text,text,text,boolean,text,boolean,text)", "{postgres=X/postgres,service_role=X/postgres}"),
}


def pinned(path: str) -> str:
    raw = (ROOT / path).read_bytes().replace(b"\r\n", b"\n")
    if sha256(raw).hexdigest() != INPUTS[path]:
        raise ValueError(f"Reviewed source changed: {path}")
    return raw.decode()


def statements(path: str):
    return [(part, parse_sql(part)[0].stmt) for part in split(pinned(path))]


def name_of(node):
    return ".".join(n.sval for n in node.funcname)


def source_of(node):
    return next(o.arg[0].sval for o in node.options if o.defname == "as")


def literal(s):
    return "NULL" if s is None else "'" + s.replace("'", "''") + "'"


def canonical_expected(definition: str, body: str) -> str:
    # Native pg_get_functiondef headers have canonical options; CREATE OR REPLACE
    # preserves them. A deliberately changed option is refused by the AST check.
    match = re.search(r"AS (\$[a-z_]*\$)([\s\S]*)\1\n?$", definition)
    if not match:
        raise ValueError("Unexpected captured function definition shape")
    return definition[:match.start(2)] + body + definition[match.end(2):]


def same_options(before: str, after_node):
    old = parse_sql(before)[0].stmt
    def facts(n):
        return {o.defname: str(o.arg) for o in n.options if o.defname != "as"}
    if facts(old) != facts(after_node):
        raise ValueError(f"Unreviewed function metadata change: {name_of(old)}")


def native_postimage():
    result = json.loads(pinned("scripts/lab/runtime-20261211/native-installed-readback.json"))[0]["runtime_readback"]
    if result["r10_qualification"] != "NOT_ACTIVATED" or result["retention_source_ready"] is not False:
        raise ValueError("Native postimage must not assert privacy activation")
    if not all(result[k] for k in ("export_binding_absent", "closure_binding_absent", "erasure_binding_absent")):
        raise ValueError("Native postimage has an active privacy binding")
    if (result["tables"], result["routines"], result["auth_count"], result["storage_count"], result["net_count"]) != (167, 761, 0, 0, 0):
        raise ValueError("Unexpected native installed surface")
    expected = {sig for sig, _ in NEW_FUNCTIONS.values()}
    definitions = result["new_function_definitions"]
    if len(definitions) != len(expected) or {f["signature"] for f in definitions} != expected:
        raise ValueError("Native new-function inventory changed")
    if not all(re.fullmatch(r"[0-9a-f]{32}", f["definition_md5"] or "") for f in definitions):
        raise ValueError("Incomplete native full-function definitions")
    return result


def assemble():
    capture = json.loads(pinned("scripts/lab/runtime-20261211/lab-preimages.json"))
    capture["functions"].append(json.loads(pinned("scripts/lab/runtime-20261211/erasure-preimage.json")))
    originals = {f["signature"].split("(")[0]: f for f in capture["functions"]
                 if f["signature"].split("(")[0] != "public.rpc_cancel_agreement"}
    native_definitions = {f["signature"]: f["definition_md5"]
                          for f in native_postimage()["new_function_definitions"]}
    out = []
    worker = statements("scripts/sql/worker_last_service_signed_withdrawal_20261211.candidate.sql")
    if len(worker) != 10 or "AI01_LAST_SERVICE_SOURCE_ONLY_NATIVE_QUALIFICATION_REQUIRED" not in worker[0][0]:
        raise ValueError("Worker source fence/statement inventory changed")
    for text, node in worker[1:]:
        if not isinstance(node, CreateFunctionStmt):
            raise ValueError("Unreviewed Worker statement")
        if name_of(node) == "private.taxonomy_validate_capture_v2":
            text, node = statements("scripts/lab/runtime-20261211/resolved-taxonomy-validator.sql")[0]
        out.append((text, node))
    base = statements("supabase/migrations/20261211010000_need_confirmed_pin_event.sql")
    if [type(n).__name__ for _, n in base] != ["AlterTableStmt", "AlterTableStmt", "IndexStmt", "CreateFunctionStmt", "CreateFunctionStmt", "GrantStmt", "GrantStmt"]:
        raise ValueError("Pin base inventory changed")
    # Do not create historical intermediate service bodies. The durable full
    # bodies below own these new signatures; grants are retained after creation.
    out.extend(base[:3])
    durable = statements("scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql")
    expected = ["TransactionStmt", "CreateStmt", "CreateStmt", "GrantStmt", "CreateFunctionStmt", "CreateFunctionStmt", "CreateTrigStmt", "CreateTrigStmt", "GrantStmt", "CreateFunctionStmt", "GrantStmt", "GrantStmt", "CreateFunctionStmt", "GrantStmt", "GrantStmt", "CreateFunctionStmt", "CreateFunctionStmt", "TransactionStmt"]
    if [type(n).__name__ for _, n in durable] != expected:
        raise ValueError("Pin durable inventory changed")
    for text, node in durable[1:-1]:
        if isinstance(node, CreateFunctionStmt) and name_of(node) == "public.rpc_save_need_location_review":
            text, node = statements("scripts/lab/runtime-20261211/resolved-pin-location-writer.sql")[0]
        out.append((text, node))
    out.extend(base[5:])
    privacy = statements("scripts/sql/ai04_pin_privacy_20261211.candidate.sql")
    if len(privacy) != 11 or "AI04_SOURCE_ONLY_NOT_QUALIFIED" not in privacy[0][0]:
        raise ValueError("Pin privacy fence/inventory changed")
    out.extend(privacy[2:-1])  # exact native preflight, six bodies, catalog update
    out.extend(statements("scripts/lab/runtime-20261211/resolved-erasure-program.sql"))
    functions = []
    for text, node in out:
        if not isinstance(node, CreateFunctionStmt):
            continue
        name = name_of(node)
        body = source_of(node)
        if name in originals:
            before = originals[name]
            same_options(before["definition"], node)
            functions.append(dict(before, source=body,
                source_md5=md5(body.encode()).hexdigest(),
                definition_md5=md5(canonical_expected(before["definition"], body).encode()).hexdigest(),
                new=False))
        else:
            signature, acl = NEW_FUNCTIONS[name]
            functions.append({"signature": signature, "source_md5": md5(body.encode()).hexdigest(),
                "definition_md5": native_definitions[signature], "owner": "postgres", "acl": acl, "new": True,
                "volatility": "s" if name in ("public.rpc_get_ai_confirmed_pin_state", "public.rpc_ai_confirmed_pin_context_service") else "v"})
    if len(functions) != 22 or len({f["signature"] for f in functions}) != 22:
        raise ValueError("Expected exactly 17 replaced and five new routines")
    return capture, out, functions


def function_guard(functions, phase):
    checks = []
    for f in functions:
        sig = literal(f["signature"])
        checks += [f"IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure({sig})) IS DISTINCT FROM {literal(f['source_md5'])}",
            f" OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure({sig})) IS DISTINCT FROM {literal(f['owner'])}",
            f" OR (SELECT proacl::text FROM pg_proc WHERE oid=to_regprocedure({sig})) IS DISTINCT FROM {literal(f['acl'])}"]
        if f.get("definition_md5"):
            checks += [f" OR md5(pg_get_functiondef(to_regprocedure({sig}))) IS DISTINCT FROM {literal(f['definition_md5'])}"]
        if f.get("new"):
            checks += [f" OR (SELECT prosecdef AND NOT proisstrict AND NOT proleakproof AND NOT proretset AND prokind='f' AND proparallel='u' AND prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND provolatile={literal(f['volatility'])} AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid=to_regprocedure({sig})) IS DISTINCT FROM true"]
        checks += [f" THEN RAISE EXCEPTION 'LAB_RUNTIME_{phase}_FUNCTION_DRIFT: %',{sig}; END IF;"]
    return "DO $functions$ BEGIN\n" + "\n".join(checks) + "\nEND $functions$"


def environment_guard():
    return """DO $environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
   AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')<>1
  OR EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active) OR EXISTS(SELECT 1 FROM net.http_request_queue)
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'LAB_RUNTIME_ENVIRONMENT_NOT_ISOLATED'; END IF;
END $environment$"""


def digest_guard(capture, phase):
    return f"""DO $digests$ BEGIN
 IF private.closure_source_digest_v5() IS DISTINCT FROM '{capture['source_digest']}'
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '{capture['erasure_digest']}'
 OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '{capture['schema_digest']}'
 THEN RAISE EXCEPTION 'LAB_RUNTIME_{phase}_R10_DIGEST_DRIFT'; END IF;
END $digests$"""


def absent_guard():
    absent = [f"to_regprocedure({literal(sig)}) IS NOT NULL" for sig, _ in NEW_FUNCTIONS.values()]
    absent += ["to_regclass('private.ai_confirmed_pin_pending') IS NOT NULL", "to_regclass('private.ai_confirmed_pin_results') IS NOT NULL",
        "EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.ai_messages'::regclass AND attname='pin_event_revision' AND NOT attisdropped)"]
    return "DO $absent$ BEGIN IF " + " OR ".join(absent) + " THEN RAISE EXCEPTION 'LAB_RUNTIME_NEW_OBJECT_EXISTS'; END IF; END $absent$"


def catalog_guard(relations, phase):
    arr = "ARRAY[" + ",".join(literal(r) for r in relations) + "]::text[]"
    return f"DO $catalog$ BEGIN IF (SELECT relations FROM private.closure_dataset_catalog_v5 WHERE data_class='AI_VOLATILE') IS DISTINCT FROM {arr} THEN RAISE EXCEPTION 'LAB_RUNTIME_{phase}_CATALOG_DRIFT'; END IF; END $catalog$"


def new_surface_guard():
    return """DO $surface$ BEGIN
 IF (SELECT count(*) FROM pg_constraint WHERE conrelid IN ('private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass)
  AND contype='f' AND confrelid='public.ai_conversations'::regclass AND confdeltype='c')<>2
 OR (SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal AND tgenabled='O'
  AND tgfoid='private.ai_pin_guard_review()'::regprocedure
  AND ((tgrelid='private.ai_task_reviews'::regclass AND tgname='ai_pin_guard_review_insert' AND tgtype=7)
    OR (tgrelid='private.ai_task_review_commands'::regclass AND tgname='ai_pin_guard_command_insert' AND tgtype=23)))<>2
 OR (SELECT count(*) FROM pg_index WHERE indexrelid='public.ai_messages_pin_event_once'::regclass AND indisunique AND indisvalid)<>1
 OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a
  WHERE c.oid IN ('private.ai_confirmed_pin_pending'::regclass,'private.ai_confirmed_pin_results'::regclass) AND a.grantee<>c.relowner)
 OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
 OR private.data_export_policy_binding() IS NOT NULL OR private.retention_ai_source_ready() IS TRUE
 THEN RAISE EXCEPTION 'LAB_RUNTIME_PIN_SURFACE_OR_GATES'; END IF;
END $surface$"""


def surface_descriptor():
    # NOT NULL is already sealed in each column's attnotnull. PostgreSQL 18
    # additionally lists it as contype='n'; omit that duplicate representation
    # so the same descriptor verifies the native PostgreSQL 17 and local 18.
    return """WITH new_tables AS (
 SELECT c.*,n.nspname||'.'||c.relname AS qualified FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE n.nspname='private' AND c.relname IN('ai_confirmed_pin_pending','ai_confirmed_pin_results')
), descriptor AS (SELECT jsonb_build_object(
 'tables',(SELECT jsonb_agg(jsonb_build_object('name',t.qualified,'kind',t.relkind,'persistence',t.relpersistence,
  'owner',pg_get_userbyid(t.relowner),'acl',t.relacl::text,'rls',t.relrowsecurity,'forceRls',t.relforcerowsecurity,
  'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notNull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attname)
   FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
   WHERE a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped),
  'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid),'validated',convalidated) ORDER BY conname)
   FROM pg_constraint WHERE conrelid=t.oid AND contype<>'n'),
  'policies',(SELECT jsonb_agg(jsonb_build_object('name',polname,'roles',polroles::text,'command',polcmd,'qual',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polname)
   FROM pg_policy WHERE polrelid=t.oid)) ORDER BY t.qualified) FROM new_tables t),
 'column',(SELECT jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'notNull',a.attnotnull,
  'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid))
  FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
  WHERE a.attrelid='public.ai_messages'::regclass AND a.attname='pin_event_revision' AND NOT a.attisdropped),
 'messageConstraint',(SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='public.ai_messages'::regclass AND conname='ai_messages_pin_event_revision_shape'),
 'indexes',(SELECT jsonb_agg(jsonb_build_object('name',c.relname,'definition',pg_get_indexdef(i.indexrelid),'valid',i.indisvalid,'ready',i.indisready) ORDER BY c.relname)
  FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid
  WHERE i.indrelid IN(SELECT oid FROM new_tables) OR i.indexrelid=to_regclass('public.ai_messages_pin_event_once')),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('relation',t.tgrelid::regclass::text,'name',t.tgname,'definition',pg_get_triggerdef(t.oid),'enabled',t.tgenabled) ORDER BY t.tgrelid::regclass::text,t.tgname)
  FROM pg_trigger t WHERE NOT t.tgisinternal AND (t.tgrelid IN(SELECT oid FROM new_tables)
   OR (t.tgrelid='private.ai_task_reviews'::regclass AND t.tgname='ai_pin_guard_review_insert')
   OR (t.tgrelid='private.ai_task_review_commands'::regclass AND t.tgname='ai_pin_guard_command_insert'))),
 'inboundForeignKeys',(SELECT jsonb_agg(jsonb_build_object('relation',c.conrelid::regclass::text,'name',c.conname,'definition',pg_get_constraintdef(c.oid)) ORDER BY c.conrelid::regclass::text,c.conname)
  FROM pg_constraint c WHERE c.contype='f' AND c.confrelid IN(SELECT oid FROM new_tables))
) AS doc)"""


def sealed_surface_guard():
    expected = native_postimage()["pin_surface_digest"]
    return "DO $surface_seal$ DECLARE actual text; BEGIN\n" + surface_descriptor() + f"""
 SELECT encode(extensions.digest(doc::text,'sha256'),'hex') INTO actual FROM descriptor;
 IF actual IS DISTINCT FROM '{expected}' THEN
  RAISE EXCEPTION 'LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT';
 END IF;
END $surface_seal$"""


def readback():
    signatures = ",".join("(" + literal(sig) + ")" for sig, _ in NEW_FUNCTIONS.values())
    return surface_descriptor() + """ SELECT jsonb_build_object(
 'source_digest',private.closure_source_digest_v5(),
 'erasure_digest',private.closure_erasure_program_digest_v5(),
 'schema_digest',private.closure_schema_digest_v5_139(),
 'r10_qualification','NOT_ACTIVATED',
 'closure_binding_absent',private.closure_binding_v5() IS NULL,
 'erasure_binding_absent',private.closure_erasure_binding_v5() IS NULL,
 'export_binding_absent',private.data_export_policy_binding() IS NULL,
 'retention_source_ready',private.retention_ai_source_ready(),
 'auth_count',(SELECT count(*) FROM auth.users),
 'storage_count',(SELECT count(*) FROM storage.objects),
 'net_count',(SELECT count(*) FROM net.http_request_queue),
 'tables',(SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('private','public') AND c.relkind IN('r','p')),
 'routines',(SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('private','public')),
 'pin_surface_digest',(SELECT encode(extensions.digest(doc::text,'sha256'),'hex') FROM descriptor),
 'pin_surface',(SELECT doc FROM descriptor),
 'new_function_definitions',(SELECT jsonb_agg(jsonb_build_object('signature',v.signature,'definition_md5',md5(pg_get_functiondef(p.oid))) ORDER BY v.signature)
 FROM (VALUES """ + signatures + """) v(signature) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v.signature))
) AS runtime_readback"""


def join(parts):
    sql = ";\n\n".join(p.rstrip().rstrip(";") for p in parts) + ";\n"
    parse_sql(sql)
    return sql


def build():
    capture, chosen, after = assemble()
    affected = {f["signature"].split("(")[0] for f in after}
    before = [f for f in capture["functions"] if f["signature"].split("(")[0] in affected]
    protected = [f for f in capture["functions"] if f["signature"].split("(")[0] not in affected]
    relations = capture["ai_volatile_relations"]
    post_relations = relations + ["private.ai_confirmed_pin_pending", "private.ai_confirmed_pin_results"]
    pre = [environment_guard(), digest_guard(capture, "PRE"), function_guard(capture["functions"], "PRE"), absent_guard(), catalog_guard(relations, "PRE")]
    post = [function_guard(after + protected, "POST"), catalog_guard(post_relations, "POST"), new_surface_guard(), sealed_surface_guard()]
    start = ["BEGIN", "SET LOCAL statement_timeout='90s'", "SET LOCAL lock_timeout='5s'", "SELECT pg_advisory_xact_lock(hashtextextended('uskoci:lab-runtime:20261211',0))"]
    install = pre + [text for text, _ in chosen] + post
    reverse = [environment_guard()] + post + [
        "DO $empty$ BEGIN IF EXISTS(SELECT 1 FROM private.ai_confirmed_pin_pending) OR EXISTS(SELECT 1 FROM private.ai_confirmed_pin_results) OR EXISTS(SELECT 1 FROM public.ai_messages WHERE pin_event_revision IS NOT NULL) THEN RAISE EXCEPTION 'LAB_RUNTIME_ROLLBACK_HAS_USER_DATA'; END IF; END $empty$",
        "DROP TRIGGER ai_pin_guard_review_insert ON private.ai_task_reviews",
        "DROP TRIGGER ai_pin_guard_command_insert ON private.ai_task_review_commands",
    ] + [f["definition"] for f in before] + [
        "DROP FUNCTION " + sig for sig, _ in NEW_FUNCTIONS.values()
    ] + [
        "DROP TABLE private.ai_confirmed_pin_results",
        "DROP TABLE private.ai_confirmed_pin_pending",
        "DROP INDEX public.ai_messages_pin_event_once",
        "ALTER TABLE public.ai_messages DROP CONSTRAINT ai_messages_pin_event_revision_shape",
        "ALTER TABLE public.ai_messages DROP COLUMN pin_event_revision",
        "UPDATE private.closure_dataset_catalog_v5 SET relations=ARRAY[" + ",".join(literal(r) for r in relations) + "]::text[] WHERE data_class='AI_VOLATILE'",
        function_guard(capture["functions"], "RESTORED"), absent_guard(), catalog_guard(relations, "RESTORED"), digest_guard(capture, "RESTORED"),
    ]
    # The previous native AI01 runner supplies only its already-reviewed fixture.
    # Its historical validator body is deliberately not part of this installer.
    spec = importlib.util.spec_from_file_location("ai01_probe", HERE.parent / "build_ai01_last_service_rollback_probe.py")
    pinned("scripts/lab/build_ai01_last_service_rollback_probe.py")
    pinned("scripts/lab/runtime-20261211/fixture-native-schema.json")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    ai01 = module.build()
    fixture = ai01[ai01.index("INSERT INTO auth.users"):ai01.index("ROLLBACK;")]
    native = pinned("scripts/lab/runtime-20261211/behavioral-probe.sql")
    # All accounts and messages are in the same transaction as the candidate
    # install. No provider, network, cron, or durable synthetic fixture is used.
    probe = start + install + [fixture, native, function_guard(after + protected, "PROBED"), readback(), "ROLLBACK"]
    return {
        "forward.sql": join(start + install + [readback(), "COMMIT"]),
        "rollback.sql": join(start + reverse + [readback(), "COMMIT"]),
        "preflight.sql": join(["BEGIN READ ONLY"] + pre + [readback(), "COMMIT"]),
        "readback.sql": join(["BEGIN READ ONLY"] + post + [readback(), "COMMIT"]),
        "postimage-guard.sql": join(["BEGIN READ ONLY", function_guard([f for f in after if f["new"]], "POST"), sealed_surface_guard(), "COMMIT"]),
        "native-rollback-probe.sql": join(probe),
        "manifest.json": json.dumps({"project": capture["project"], "scope": "AI01 + AI04 + AI05; LAB only",
            "captured_on": capture["captured_on"], "r10_qualification": "NOT_ACTIVATED",
            "preimage": {k: capture[k] for k in ("source_digest", "erasure_digest", "schema_digest")},
            "native_installed_postimage": {k: native_postimage()[k] for k in ("source_digest", "erasure_digest", "schema_digest", "pin_surface_digest")},
            "native_qualification": {"probe_sha256": "d76ab2b5fbc6e449a22b1a8af53cffbc09e0b8f0b860b2aa9a9af1c9ca06f0df",
                "probe_result": "PASS_WITH_FINAL_ROLLBACK", "installed_forward_sha256": "767753e63ee438aab2543a4bd1579ff2c053d9950c674db7b72ae5a68bd7ddd9",
                "installed_readback": "PASS", "subsequent_change": "Only full new-function metadata and pin-surface guards were sealed from native readback; executable application definitions are unchanged."},
            "inputs": INPUTS, "functions": [{k:v for k,v in f.items() if k not in ("source", "definition")} for f in after],
            "preserved_functions": [f["signature"] for f in protected],
            "composition_resolution": "Use captured LAB validator plus empty WORKER slot guard; preserve idempotent EXTEND_MODE and retired lexical grammar."}, ensure_ascii=False, indent=2) + "\n",
    }


if __name__ == "__main__":
    for filename, contents in build().items():
        (HERE / filename).write_text(contents)
        print(filename, sha256(contents.encode()).hexdigest(), len(contents.encode()))
