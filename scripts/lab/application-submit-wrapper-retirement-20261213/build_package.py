"""Build SQL-006 from exact LAB definitions. No network or database writes.

The only replacement is the reviewed erasure digest's explicit function inventory.
Deployable SQL contains the complete definition; it never patches live SQL text.
"""
from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
LEGACY = (
    "rpc_submit_response", "rpc_submit_response_with_capacity_v1",
    "rpc_read_response_submit_result", "rpc_read_response_submit_result_with_capacity_v1",
)
CANONICAL = ("rpc_submit_response_with_scope_v2", "rpc_read_response_submit_result_with_scope_v2")
DIGEST = "closure_erasure_program_digest_v5"


def literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def body(definition: str) -> str:
    return re.search(r"AS \$function\$(.*?)\$function\$", definition, re.S).group(1)


def inputs():
    image = json.loads((HERE / "preimage.json").read_text())
    live = json.loads((HERE / "preflight-readback.json").read_text())
    functions = {f["name"]: f for f in image["functions"]}
    for f in functions.values():
        if "definition" in f:
            assert hashlib.md5(f["definition"].encode()).hexdigest() == f["definition_md5"]
            assert hashlib.md5(body(f["definition"]).encode()).hexdigest() == f["body_md5"]
    assert live["source_ready"] is False
    return functions, live


def replacement(functions):
    original = functions[DIGEST]["definition"]
    lines = original.splitlines(keepends=True)
    names = {"rpc_submit_response", "rpc_submit_response_with_capacity_v1", "rpc_read_response_submit_result_with_capacity_v1"}
    removed = []
    result = []
    for line in lines:
        match = re.match(r"\s*'public\.(rpc_[a-z0-9_]+)\(", line)
        if match and match.group(1) in names:
            if not removed:
                result.extend("  " + literal(functions[name]["signature"]) + ",\n" for name in CANONICAL)
            removed.append(match.group(1))
        else:
            result.append(line)
    assert set(removed) == names and len(removed) == 3
    return "".join(result)


def preview_sql(functions, candidate):
    # Project the real pg_proc metadata with the one changed body. PostgreSQL
    # itself calculates the digest; no OID/hash emulation is used in Python.
    removed = ",".join("to_regprocedure(" + literal(functions[n]["signature"]) + ")" for n in LEGACY)
    erasure = body(candidate).strip().rstrip(";")
    assert erasure.count("from pg_proc p") == 1
    erasure = erasure.replace("from pg_proc p", "from projected_proc p")
    source = body(functions["closure_source_digest_v5"]["definition"]).strip().rstrip(";")
    assert source.count("private.closure_erasure_program_digest_v5()") == 1
    source = source.replace("private.closure_erasure_program_digest_v5()", "(SELECT digest FROM projected_erasure)")
    source = source.replace("join pg_proc p", "join projected_proc p")
    return "\n".join([
        "-- READ ONLY: calculate expected R10 digests without replacing or dropping any object.",
        "BEGIN READ ONLY;", "SET LOCAL search_path=pg_catalog;",
        "WITH projected_proc AS (",
        " SELECT p.oid,p.proowner,p.proacl,p.prosecdef,p.proisstrict,p.provolatile,p.prolang,",
        " p.proconfig,p.proargtypes,p.prorettype,CASE WHEN p.oid='private.closure_erasure_program_digest_v5()'::regprocedure",
        " THEN " + literal(body(candidate)) + " ELSE p.prosrc END AS prosrc",
        " FROM pg_proc p WHERE p.oid NOT IN (" + removed + ")",
        "), projected_erasure AS (" + erasure + "), projected_source AS (" + source + ")",
        "SELECT jsonb_build_object('captured_at',clock_timestamp(),'status','READ_ONLY_PROJECTED_NOT_APPLIED',",
        " 'transaction_read_only',current_setting('transaction_read_only'),",
        " 'schema_digest',private.closure_schema_digest_v5_139(),",
        " 'before_erasure_digest',private.closure_erasure_program_digest_v5(),",
        " 'before_source_digest',private.closure_source_digest_v5(),",
        " 'erasure_digest',(SELECT * FROM projected_erasure),",
        " 'source_digest',(SELECT * FROM projected_source),",
        " 'source_ready',private.retention_ai_source_ready()) AS preview;",
        "ROLLBACK;", "",
    ]).replace("projected_erasure AS (", "projected_erasure(digest) AS (")


def metadata_guard(entries, code):
    rows = [{k: f[k] for k in ("signature", "definition_md5", "owner", "acl")} for f in entries]
    return "\n".join([
        " IF EXISTS(SELECT 1 FROM jsonb_array_elements(" + literal(json.dumps(rows, separators=(",", ":"))) + "::jsonb) x",
        "  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')",
        "  WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM x->>'definition_md5'",
        "   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner' OR p.proacl::text IS DISTINCT FROM x->>'acl')",
        " THEN RAISE EXCEPTION '" + code + "'; END IF;",
    ])


def digest_guard(values):
    return "\n".join([
        " IF private.closure_schema_digest_v5_139() IS DISTINCT FROM " + literal(values["schema_digest"]),
        "  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM " + literal(values["erasure_digest"]),
        "  OR private.closure_source_digest_v5() IS DISTINCT FROM " + literal(values["source_digest"]),
        " THEN RAISE EXCEPTION 'SQL006_R10_DIGEST_DRIFT'; END IF;",
    ])


ENVIRONMENT = """DO $environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR to_regclass('uskoci_lab.environment_marker') IS NULL
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
 IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'SQL006_WRONG_LAB'; END IF;
END $environment$;"""
GATES = """ IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL OR private.retention_execution_binding() IS NOT NULL
  OR private.retention_ai_source_ready() IS DISTINCT FROM false
  OR EXISTS(SELECT 1 FROM private.closure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
  OR EXISTS(SELECT 1 FROM private.account_closure_requests WHERE state IN ('READY','EXECUTING','FAILED'))
 THEN RAISE EXCEPTION 'SQL006_R10_GATES_NOT_CLOSED'; END IF;"""


def dependencies(functions):
    targets = ",".join("to_regprocedure(" + literal(functions[n]["signature"]) + ")" for n in LEGACY)
    permitted = targets + ",to_regprocedure('private.closure_erasure_program_digest_v5()'),to_regprocedure('private.push_suppression(public.notification_deliveries)')"
    pattern = r"\mrpc_(submit_response|read_response_submit_result)(_with_capacity_v1)?\M"
    return "\n".join([
        " IF EXISTS(SELECT 1 FROM pg_depend WHERE refclassid='pg_proc'::regclass AND refobjid IN (" + targets + "))",
        "  OR EXISTS(SELECT 1 FROM cron.job WHERE command ~ " + literal(pattern) + ")",
        "  OR EXISTS(SELECT 1 FROM pg_proc WHERE prosrc ~ " + literal(pattern) + " AND oid NOT IN (" + permitted + "))",
        " THEN RAISE EXCEPTION 'SQL006_UNREVIEWED_CALLER'; END IF;",
    ])


def absence(functions):
    return " IF " + " OR ".join("to_regprocedure(" + literal(functions[n]["signature"]) + ") IS NOT NULL" for n in LEGACY) + " THEN RAISE EXCEPTION 'SQL006_RETIRED_FUNCTION_PRESENT'; END IF;"


def restore_acl(f):
    signature = f["signature"]
    roles = re.findall(r"(?:\{|,)([a-z_]+)=X/postgres", f["acl"])
    assert f["owner"] == "postgres" and roles and roles[0] == "postgres"
    return "\n".join([
        "ALTER FUNCTION " + signature + " OWNER TO postgres;",
        "REVOKE ALL ON FUNCTION " + signature + " FROM PUBLIC,anon,authenticated,service_role;",
        *["GRANT EXECUTE ON FUNCTION " + signature + " TO " + role + ";" for role in roles],
    ])


def build():
    functions, live = inputs()
    candidate = replacement(functions)
    (HERE / "preview-digests.sql").write_text(preview_sql(functions, candidate))
    if not (HERE / "digest-preview.json").exists():
        return
    after = json.loads((HERE / "digest-preview.json").read_text())
    assert after["status"] == "READ_ONLY_PROJECTED_NOT_APPLIED" and after["transaction_read_only"] == "on"
    assert after["before_erasure_digest"] == live["erasure_digest"] and after["before_source_digest"] == live["source_digest"]
    assert after["schema_digest"] == live["schema_digest"] and after["source_ready"] is False
    changed = dict(functions[DIGEST], definition=candidate,
                   definition_md5=hashlib.md5(candidate.encode()).hexdigest(), body_md5=hashlib.md5(body(candidate).encode()).hexdigest())
    preserved = [f for name, f in functions.items() if name not in (*LEGACY, DIGEST)]
    common_start = "\n".join([
        "-- SQL-006. LAB fvyqqudqvizjrxaflhex only. DEV is read-only.",
        "-- No business writer, command journal, legal policy or readiness pin changes.",
        "BEGIN;", "SET LOCAL lock_timeout='5s';", "SET LOCAL statement_timeout='45s';",
        "SET LOCAL search_path=pg_catalog;", ENVIRONMENT,
        "LOCK TABLE private.closure_source_v5,private.closure_erasure_source_v5,private.closure_executions_v5 IN SHARE ROW EXCLUSIVE MODE;",
    ])
    forward = "\n".join([
        common_start, "DO $preflight$ BEGIN", GATES,
        metadata_guard(functions.values(), "SQL006_PREIMAGE_DRIFT"), digest_guard(live), dependencies(functions), "END $preflight$;",
        "-- BEGIN SQL006 CHANGE", candidate.rstrip() + ";",
        *["DROP FUNCTION " + functions[n]["signature"] + ";" for n in LEGACY],
        "-- END SQL006 CHANGE", "DO $postflight$ BEGIN", GATES, absence(functions),
        metadata_guard([*preserved, changed], "SQL006_POSTIMAGE_DRIFT"), digest_guard(after), "END $postflight$;", "COMMIT;", "",
    ])
    rollback = "\n".join([
        common_start, "DO $preflight$ BEGIN", GATES, absence(functions),
        metadata_guard([*preserved, changed], "SQL006_ROLLBACK_PREIMAGE_DRIFT"), digest_guard(after), "END $preflight$;",
        "-- BEGIN SQL006 RESTORE", "SET LOCAL check_function_bodies=off;",
        *[functions[n]["definition"].rstrip() + ";\n" + restore_acl(functions[n]) for n in LEGACY],
        functions[DIGEST]["definition"].rstrip() + ";", "-- END SQL006 RESTORE",
        "DO $postflight$ BEGIN", GATES, metadata_guard(functions.values(), "SQL006_ROLLBACK_POSTIMAGE_DRIFT"),
        digest_guard(live), "END $postflight$;", "COMMIT;", "",
    ])
    (HERE / "forward.sql").write_text(forward)
    (HERE / "rollback.sql").write_text(rollback)
    def without_transaction(sql):
        return re.sub(r"^COMMIT;\n", "", re.sub(r"^BEGIN;\n", "", sql, flags=re.M), flags=re.M)
    def trace(label):
        return "\n".join([
            "INSERT INTO pg_temp.sql006_probe(phase,detail) SELECT " + literal(label) + ",jsonb_build_object(",
            " 'schema_digest',private.closure_schema_digest_v5_139(),",
            " 'erasure_digest',private.closure_erasure_program_digest_v5(),",
            " 'source_digest',private.closure_source_digest_v5(),",
            " 'source_ready',private.retention_ai_source_ready());",
        ])
    rehearsal = "\n".join([
        "-- Controlled native rehearsal: all changes and the temporary trace are rolled back.",
        "-- Execute only after review. No user fixture, policy activation, provider call or durable migration.",
        "BEGIN;", ENVIRONMENT,
        "CREATE TEMP TABLE sql006_probe(sequence integer GENERATED ALWAYS AS IDENTITY,phase text,detail jsonb) ON COMMIT DROP;",
        trace("BEFORE"), without_transaction(forward), trace("FORWARD"),
        without_transaction(rollback), trace("RESTORED"),
        "SELECT jsonb_agg(jsonb_build_object('phase',phase,'detail',detail) ORDER BY sequence) AS sql006_rehearsal FROM pg_temp.sql006_probe;",
        "ROLLBACK;", "",
    ])
    (HERE / "native-rollback-probe.sql").write_text(rehearsal)
    qualified = "\n".join([
        "-- Reviewed atomic native qualification and application. All guards must pass before the only COMMIT.",
        "-- Exact forward -> exact rollback -> exact forward; no provider calls or user fixtures.",
        "BEGIN;", ENVIRONMENT,
        "CREATE TEMP TABLE sql006_probe(sequence integer GENERATED ALWAYS AS IDENTITY,phase text,detail jsonb) ON COMMIT DROP;",
        trace("BEFORE"), without_transaction(forward), trace("FORWARD"),
        without_transaction(rollback), trace("RESTORED"),
        without_transaction(forward), trace("FINAL"),
        "SELECT jsonb_agg(jsonb_build_object('phase',phase,'detail',detail) ORDER BY sequence) AS sql006_qualified_forward FROM pg_temp.sql006_probe;",
        "COMMIT;", "",
    ])
    (HERE / "native-qualified-forward.sql").write_text(qualified)
    manifest = {"status": "SOURCE_CANDIDATE_NOT_APPLIED", "project_ref": "fvyqqudqvizjrxaflhex",
                "before": {k: live[k] for k in ("schema_digest", "erasure_digest", "source_digest")},
                "projected_after": {k: after[k] for k in ("schema_digest", "erasure_digest", "source_digest")},
                "changed_erasure_definition_md5": changed["definition_md5"], "changed_erasure_body_md5": changed["body_md5"],
                "files": {n: hashlib.sha256((HERE / n).read_bytes()).hexdigest() for n in ("preimage.json", "forward.sql", "rollback.sql", "preview-digests.sql", "native-rollback-probe.sql", "native-qualified-forward.sql")}}
    (HERE / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    build()
