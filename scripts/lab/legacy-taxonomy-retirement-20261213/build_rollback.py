"""Rebuild SQL-018 rollback from its immutable historical capture subset.

This extracts only the seven empty lexical tables and four helpers. It does not
read the mutable current fresh installer or claim that historical replay is current.
"""

from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCE = Path(__file__).with_name("rollback-preimage.json")
EXPECTED_SHA256 = "f7ac54440b397cd38bebf12f22c6b08195589522a8b18555fc5f49f7abdd9542"
ORIGINAL_CAPTURE_SHA256 = "15d0a16eafe0a97aeca90d5fc5ac696b9705d3147c5992de8096d10a46612237"
TABLES = (
    "work_taxonomy_legacy_kind_map",
    "work_taxonomy_risk_actions",
    "work_taxonomy_sentence_prefixes",
    "work_taxonomy_service_meanings",
    "work_taxonomy_service_scopes",
    "work_taxonomy_service_verbs",
    "work_taxonomy_standard_coverage",
)
FUNCTIONS = (
    "taxonomy_check_standard_coverage_v1",
    "taxonomy_requirement_tier_inherited_v1",
    "taxonomy_service_meaning_ids_v1",
    "taxonomy_service_needs_disambiguation_v1",
)


def one(pattern: str, text: str) -> str:
    matches = re.findall(pattern, text, re.M | re.S)
    assert len(matches) == 1, (pattern, len(matches))
    return matches[0].strip()


def load_source() -> str:
    raw = SOURCE.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == EXPECTED_SHA256
    captured = json.loads(raw)
    assert captured["schemaVersion"] == "USKOCI_SQL018_ROLLBACK_PREIMAGE_V1"
    assert captured["source"]["sha256"] == ORIGINAL_CAPTURE_SHA256
    assert len(captured["statements"]) == 121
    return "\n\n".join(captured["statements"])


def build() -> str:
    source = load_source()
    table_group = "|".join(TABLES)
    simple = [
        line.strip()
        for line in source.splitlines()
        if re.match(r'^ALTER TABLE "private"\."(?:' + table_group + r')" ', line)
        or re.match(r'^CREATE INDEX .+ ON private\.(?:' + table_group + r') ', line)
        or re.match(r'^CREATE TRIGGER .+ ON private\.(?:' + table_group + r') ', line)
        or re.match(r'^GRANT .+ ON TABLE "private"\."(?:' + table_group + r')" ', line)
        or re.match(r'^GRANT EXECUTE ON FUNCTION "private"\."(?:' + "|".join(FUNCTIONS) + r')"', line)
    ]
    assert len(simple) == 110, len(simple)
    table_defs = [one(r'^CREATE TABLE "private"\."' + name + r'" \(.*?^\);', source) for name in TABLES]
    function_defs = [one(r'^CREATE OR REPLACE FUNCTION private\.' + name + r'\([^\n]*?\).*?\$function\$;', source) for name in FUNCTIONS]
    defaults = [s for s in simple if " SET DEFAULT " in s]
    storage = [s for s in simple if " SET STORAGE " in s]
    constraints = [s for s in simple if " ADD CONSTRAINT " in s]
    indexes = [s for s in simple if s.startswith("CREATE INDEX ")]
    rls = [s for s in simple if " ROW LEVEL SECURITY;" in s]
    triggers = [s for s in simple if s.startswith("CREATE TRIGGER ")]
    grants = [s for s in simple if s.startswith("GRANT ")]
    counts = (len(defaults), len(storage), len(constraints), len(indexes), len(rls), len(triggers), len(grants))
    assert counts == (8, 28, 35, 3, 14, 1, 21), counts
    table_names = ",".join("'" + n + "'" for n in TABLES)
    function_names = ",".join("'" + n + "'" for n in FUNCTIONS)
    preflight = f"""BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='30s';
DO $preflight$ BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '1880d4ea235d274b4d59f4c8c4d05499cb1209ab293317853d43f08468b27a97'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '66e2532bc05e86df91bd3768945afaecb939cec894dce5c215584807729192e9'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '9b08c2a37c3f91df768f638242b0cf5f7c7944fa070b5bd4ef725459b2c92184'
  OR EXISTS (SELECT 1 FROM private.closure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_erasure_source_v5)
  OR EXISTS (SELECT 1 FROM private.closure_executions_v5 WHERE binding IS NOT NULL)
  OR EXISTS (SELECT 1 FROM pg_class WHERE relnamespace='private'::regnamespace AND relname = ANY(ARRAY[{table_names}]))
  OR EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace='private'::regnamespace AND proname = ANY(ARRAY[{function_names}]))
 THEN RAISE EXCEPTION 'SQL018_ROLLBACK_PREFLIGHT'; END IF;
END $preflight$;
"""
    section = lambda title, values: "\n-- " + title + "\n" + "\n".join(values) + "\n"
    body = preflight + section("Captured table definitions", table_defs)
    body += section("Captured helper definitions", function_defs)
    body += section("Defaults", defaults) + section("Storage", storage)
    body += section("Constraints", constraints) + section("Indexes", indexes)
    body += section("Row security", rls) + section("Trigger", triggers)
    body += section("Privileges", [*(f'REVOKE ALL ON TABLE private.{name} FROM PUBLIC, anon, authenticated, service_role;' for name in TABLES), *(f'REVOKE ALL ON FUNCTION private.{name}({"uuid,uuid" if name == "taxonomy_requirement_tier_inherited_v1" else "text" if name in ("taxonomy_service_meaning_ids_v1", "taxonomy_service_needs_disambiguation_v1") else ""}) FROM PUBLIC, anon, authenticated, service_role;' for name in FUNCTIONS), *grants])
    body += """\nDO $postflight$ BEGIN
 IF private.closure_schema_digest_v5_139() IS DISTINCT FROM '431d9c3d17ef6d4f6007a01e5a860a03ff0cdcabd78a46362938cf76862616c3'
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'acaaf8deae4a710657c8cb9cc4a28564cfdd94406bd23fceb8c48112ad52b807'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '3e0412982530f9228a8f8dd8f78e27de826b135b3bfb049f35ea63c6f81100e4'
 THEN RAISE EXCEPTION 'SQL018_ROLLBACK_POSTFLIGHT'; END IF;
END $postflight$;
COMMIT;
"""
    return "\n".join(line.rstrip() for line in body.splitlines()) + "\n"


if __name__ == "__main__":
    output = Path(__file__).with_name("rollback.sql")
    output.write_text(build(), encoding="utf-8", newline="\n")
    print(output)
