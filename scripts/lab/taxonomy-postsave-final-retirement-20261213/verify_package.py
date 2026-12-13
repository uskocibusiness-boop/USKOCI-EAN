"""Verify recovered SQL provenance and scope without a database connection.

Uses the same pglast PostgreSQL parser as the existing LAB build tools.
Outer SQL parsing does not establish PL/pgSQL execution or a native roundtrip.
"""

from __future__ import annotations

import hashlib
import json
import re

from pglast import ast, parse_sql

from build_rollback import HERE, ROOT, build, function_definition, json_values


CHANGED_FUNCTIONS = {
    "private.closure_erasure_program_digest_v5",
    "private.closure_redaction_patch_v5",
    "private.closure_redaction_relations_v5",
    "private.closure_redaction_scope_v5",
    "private.closure_source_digest_v5",
    "private.closure_taxonomy_inventory_v1",
    "private.closure_taxonomy_patch_v1",
}
REMOVED_TABLES = {
    "private.work_taxonomy_binding_control_v1",
    "private.work_taxonomy_review_outbox_control_v1",
    "private.work_taxonomy_review_outbox_v1",
}
REMOVED_FUNCTIONS = {
    "private.taxonomy_queue_review_after_save_v1()",
    "public.rpc_taxonomy_bind_ready_reviews_service(integer)",
    "public.rpc_taxonomy_claim_reviewed_batches_service(integer)",
    "public.rpc_taxonomy_finalize_reviewed_batch_service(uuid,uuid,text)",
    "public.rpc_taxonomy_reconcile_reviewed_outbox_service(integer)",
}


def validate_boundary(text: str) -> None:
    statements = parse_sql(text)
    changed = {
        ".".join(part.sval for part in item.stmt.funcname)
        for item in statements if isinstance(item.stmt, ast.CreateFunctionStmt)
    }
    assert changed == CHANGED_FUNCTIONS, changed
    assert set(re.findall(r"^DROP TABLE (\S+) RESTRICT;", text, re.M)) == REMOVED_TABLES
    assert set(re.findall(r"^DROP FUNCTION (.+) RESTRICT;", text, re.M)) == REMOVED_FUNCTIONS
    for item in statements:
        if isinstance(item.stmt, ast.DropStmt):
            assert int(item.stmt.behavior) == 0, "DROP must use RESTRICT"
    assert "private.retention_ai_source_ready() IS DISTINCT FROM false" in text
    assert not re.search(
        r"^(INSERT INTO|UPDATE|DELETE FROM) (?:private\.(?:retention_policy|legal_document|closure_source_v5|closure_erasure_source_v5)|public\.)",
        text, re.M,
    ), "The recovered package must not write legal/policy seals or public user data"


def main() -> dict:
    forward_bytes = (HERE / "forward.sql").read_bytes()
    forward = forward_bytes.decode()
    rollback_bytes = (HERE / "rollback.sql").read_bytes()
    rollback = rollback_bytes.decode()
    assert hashlib.md5(forward_bytes).hexdigest() == "83d1b227101e64f8febead7022b4edd9"
    assert rollback_bytes == build().encode()
    validate_boundary(forward)
    proof = json.loads((ROOT / "docs/plan/proofs/lab-taxonomy-postsave-final-retirement-20261213.json").read_text())
    expected = {
        row["identity"]: row
        for value in json_values(forward)
        if isinstance(value, list) and value and isinstance(value[0], dict) and "identity" in value[0]
        for row in value
    }
    assert len(proof["functions"]) == 18
    for actual in proof["functions"]:
        row = expected[actual["identity"]]
        for key in ("owner", "acl"):
            assert actual[key] == row[key], (actual["identity"], key)
        fingerprint = "source_md5" if "source_md5" in row else "definition_md5"
        assert actual[fingerprint] == row[fingerprint], (actual["identity"], fingerprint)
    manifest = json.loads((HERE / "preimage-manifest.json").read_text())
    assert len(manifest["functions"]) == 12
    for row in manifest["functions"]:
        function_definition(rollback, row["identity"], row["definition_md5"])

    negative_controls = {}
    for name, mutant in {
        "extra_v2_drop": forward + "\nDROP TABLE private.work_taxonomy_review_batches_v1 RESTRICT;\n",
        "cascade": forward.replace("DROP TABLE private.work_taxonomy_review_outbox_v1 RESTRICT;", "DROP TABLE private.work_taxonomy_review_outbox_v1 CASCADE;"),
        "readiness_override": forward + "\nCREATE OR REPLACE FUNCTION private.retention_ai_source_ready() RETURNS boolean LANGUAGE sql AS $$ SELECT true $$;\n",
        "legal_policy_write": forward + "\nUPDATE private.retention_policy_sets SET active=true;\n",
    }.items():
        try:
            validate_boundary(mutant)
        except AssertionError:
            negative_controls[name] = "REJECTED"
        else:
            raise AssertionError("Unrejected negative control: " + name)

    return {
        "forward_sha256": hashlib.sha256(forward_bytes).hexdigest(),
        "rollback_sha256": hashlib.sha256(rollback_bytes).hexdigest(),
        "top_level_statement_count": {
            name: len(parse_sql((HERE / name).read_text()))
            for name in ("forward.sql", "rollback.sql", "readback.sql")
        },
        "restored_function_preimages": 12,
        "live_function_pin_matches": 18,
        "negative_source_controls": negative_controls,
        "native_or_hosted_database_execution": "NOT_PERFORMED",
    }


if __name__ == "__main__":
    print(json.dumps(main(), indent=2))
