"""Reconstruct AI-006's exact preimage from the ledger and pinned Git sources.

This builds a guarded rollback artifact. It never connects to a database.
The rollback is not evidence that a hosted/native rollback has been executed.
"""

from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FORWARD_SHA256 = "166067ccd1de319358d4d6b0732c51af0522ce5322fd63c4328ad15a9bc7069b"


def sql_literal(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def identifier(value: str) -> str:
    assert re.fullmatch(r"[a-z_][a-z_0-9]*", value), value
    return '"' + value + '"'


def json_values(sql: str) -> list:
    values = []
    for match in re.finditer(r"'((?:[^']|'')*)'::jsonb", sql):
        try:
            values.append(json.loads(match.group(1).replace("''", "'")))
        except json.JSONDecodeError:
            continue
    return values


def function_definition(source: str, identity: str, expected_md5: str) -> str:
    name = identity.split("(", 1)[0]
    matches = []
    for match in re.finditer(
        r"CREATE OR REPLACE FUNCTION " + re.escape(name)
        + r"\([^\n]*\).*?AS (\$[\w]*\$).*?\1;?",
        source, re.S,
    ):
        definition = match.group(0).rstrip(";") + "\n"
        if hashlib.md5(definition.encode()).hexdigest() == expected_md5:
            matches.append(definition)
    assert matches and len(set(matches)) == 1, (identity, len(matches))
    return matches[0].rstrip("\n") + ";"


def build() -> str:
    raw = (HERE / "forward.sql").read_bytes()
    assert hashlib.sha256(raw).hexdigest() == FORWARD_SHA256
    forward = raw.decode()
    manifest = json.loads((HERE / "preimage-manifest.json").read_text())
    values = json_values(forward)
    tables = next(v for v in values if isinstance(v, list) and v
                  and isinstance(v[0], dict) and "columns" in v[0])
    dataset = next(v for v in values if isinstance(v, list) and v
                   and isinstance(v[0], dict) and "data_class" in v[0])
    cron = next(v for v in values if isinstance(v, dict) and "jobid" in v)
    assert cron["active"] is False and cron["jobid"] == 6
    preflight = re.search(r"DO \$preflight\$ BEGIN\n(.*?)END \$preflight\$;", forward, re.S).group(1)
    postflight = re.search(r"DO \$postflight\$ BEGIN\n(.*?)END \$postflight\$;", forward, re.S).group(1)
    lab_guard = preflight[:preflight.index(" IF private.closure_binding_v5()")]
    parts = [
        "-- AI-006 rollback reconstructed from the exact prior ledger guards and Git preimages.",
        "-- This artifact has not been executed on LAB. No legal/source readiness pin is changed.",
        "-- Restore only the captured disabled Cron row; do not schedule or activate external work.",
        "BEGIN;",
        "SET LOCAL lock_timeout='5s';",
        "SET LOCAL statement_timeout='45s';",
        "LOCK TABLE private.closure_dataset_catalog_v5 IN SHARE ROW EXCLUSIVE MODE;",
        "DO $rollback_preflight$ BEGIN\n" + lab_guard + postflight
        + " IF EXISTS(SELECT 1 FROM cron.job WHERE jobid=6) THEN RAISE EXCEPTION 'AI006_ROLLBACK_CRON_ID_REUSED'; END IF;\n"
        + "END $rollback_preflight$;",
    ]
    for table in tables:
        relation = identifier(table["schema"]) + "." + identifier(table["name"])
        columns = []
        for column in table["columns"]:
            assert not column["identity"] and not column["generated"]
            definition = identifier(column["name"]) + " " + column["type"]
            if column["default"] is not None:
                definition += " DEFAULT " + column["default"]
            if column["not_null"]:
                definition += " NOT NULL"
            columns.append(definition)
        columns.extend("CONSTRAINT " + identifier(c["name"]) + " " + c["definition"]
                       for c in table["constraints"])
        parts.append("CREATE TABLE " + relation + " (\n " + ",\n ".join(columns) + "\n);")
        parts.extend([
            "ALTER TABLE " + relation + " OWNER TO postgres;",
            "REVOKE ALL ON TABLE " + relation + " FROM PUBLIC,anon,authenticated,service_role;",
            "GRANT ALL ON TABLE " + relation + " TO postgres;",
        ])
        if table["rls"]:
            parts.append("ALTER TABLE " + relation + " ENABLE ROW LEVEL SECURITY;")
        assert not table["force_rls"] and table["policies"] is None
        parts.extend(index + ";" for index in (table["indexes"] or []))
        for trigger in table["triggers"] or []:
            assert trigger["enabled"] == "O"
            parts.append(trigger["definition"] + ";")

    for entry in manifest["functions"]:
        raw_source = (ROOT / entry["path"]).read_bytes()
        assert hashlib.sha256(raw_source).hexdigest() == entry["source_sha256"], entry["path"]
        identity = entry["identity"]
        parts.append(function_definition(raw_source.decode(), identity, entry["definition_md5"]))
        parts.extend([
            "ALTER FUNCTION " + identity + " OWNER TO postgres;",
            "REVOKE ALL ON FUNCTION " + identity + " FROM PUBLIC,anon,authenticated,service_role;",
            "GRANT ALL ON FUNCTION " + identity + " TO postgres;",
        ])
        if "service_role=X/postgres" in entry["acl"]:
            parts.append("GRANT EXECUTE ON FUNCTION " + identity + " TO service_role;")
        assert entry["acl"] in ("{postgres=X/postgres}", "{postgres=X/postgres,service_role=X/postgres}")

    for name in ("work_taxonomy_binding_control_v1", "work_taxonomy_review_outbox_control_v1"):
        parts.append("INSERT INTO private." + name + "(singleton,enabled) VALUES(true,true);")
    for row in dataset:
        relations = "ARRAY[" + ",".join(sql_literal(r) for r in row["relations"]) + "]::text[]"
        parts.append("UPDATE private.closure_dataset_catalog_v5 SET relations=" + relations
                     + " WHERE data_class=" + sql_literal(row["data_class"]) + ";")
    cron_json = json.dumps(cron, separators=(",", ":"))
    parts.append("INSERT INTO cron.job SELECT * FROM jsonb_populate_record(NULL::cron.job,"
                 + sql_literal(cron_json) + "::jsonb);")
    parts.append("DO $rollback_postflight$ BEGIN\n" + preflight + "END $rollback_postflight$;")
    parts.append("COMMIT;")
    return "\n".join(parts) + "\n"


if __name__ == "__main__":
    output = build()
    (HERE / "rollback.sql").write_bytes(output.encode())
    print(json.dumps({"file": "rollback.sql", "bytes": len(output.encode()),
                      "sha256": hashlib.sha256(output.encode()).hexdigest()}))
