"""Build source-pinned LAB forward/rollback SQL for the reviewed C01/P01/P02 fixes.

The generator writes outside Git and never connects to a database. The SQL it
emits refuses any project without the isolated LAB marker and exact preimage.
"""

from __future__ import annotations

import hashlib
from pathlib import Path

from pglast import parse_sql, split


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT.parent / "USKOCI-DEV-REFERENCE-20261211/generated"
BASE_SOURCE = "a0135c6a1683f09fa4ab840010813d69c7773e131480cdd9eb368f7995ea1a75"
BASE_ERASURE = "673509805dcdb42392d729f96ba5be6fffe2e25b2534227cf8846555a3e9db59"
BASE_SCHEMA = "6ea37972d4590caf1c06b3a3fffd48e9e9dafcb1756ac18f6fd272e9c7b53a2a"

SOURCES = (
    ("scripts/sql/retire_candidate_evidence_20261210.candidate.sql", "92f814fd116deb90a0b7fcf680d5c2501d9a9d59a6c079634ef39c3d3db9ec1f", 2),
    ("scripts/sql/push_block_recheck_20261211.candidate.sql", "61ea966e5b09d04bea635194f99f893c5568c809ceb62c5c25f41db470559b1a", 1),
    ("scripts/sql/push_inspection_window_20261211.candidate.sql", "6f6b74227a6747ded39a3b876df5b510505b0436b6bb5c0ccd7264c8f2970818", 1),
)
ORIGINALS = (
    ("supabase/schema/current/public.rpc_list_need_candidates__080d6b34891bb46b.sql", "99e8b36be17bab2d14cf98457faa9085bc3fdeb5db36f3954dc5e691341577bd"),
    ("supabase/schema/current/public.rpc_list_need_candidates_page__ebdd5bb90be9ec6b.sql", "714dbc2df98c3232d6c332e9ea6a48728c729287f4653d91b7dc74f862d9c4c9"),
    ("supabase/schema/current/private.push_suppression__66c27c9913c2a3f0.sql", "a4da0b9be0cd2b5ff4c6ce4b2dcbbb67aada46393e8813e70ae570adcf9bf3e6"),
    ("supabase/schema/current/public.rpc_claim_push_transport__a54a14ed8f428773.sql", "16e2a44f0a40b097ea4342b4a61f20200015330d4cd3d5be3dece288b8520c5f"),
)
FUNCTIONS = (
    ("public.rpc_list_need_candidates(uuid)", "de1129b349092b267043ad98c174369e", "b52cad31f917bacd60b156c09fb32bf8"),
    ("public.rpc_list_need_candidates_page(uuid,integer,timestamptz,uuid)", "bf81b442d060cf12281add487c5b6a18", "31fda0d5d8a777c65e924ee50cd01ade"),
    ("private.push_suppression(public.notification_deliveries)", "7db451ec7743d79272d764d74737f0bf", "8404411a7c856627ece2c28f5b3cc350"),
    ("public.rpc_claim_push_transport(text)", "60d39927470ef866f7757212ea1ddfe1", "97eb39ee34189c7ba8b4a8d826bbc35e"),
)


def pinned_text(relative: str, expected_sha: str) -> str:
    raw = (ROOT / relative).read_bytes()
    actual = hashlib.sha256(raw).hexdigest()
    if actual != expected_sha:
        raise RuntimeError(f"source drift: {relative}: {actual}")
    return raw.decode("utf-8-sig")


def lab_guard(label: str, before: bool) -> str:
    conditions = [
        "current_user <> 'postgres'",
        "current_database() <> 'postgres'",
        "NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')",
        "EXISTS (SELECT 1 FROM auth.users)",
        "EXISTS (SELECT 1 FROM storage.objects)",
        "EXISTS (SELECT 1 FROM cron.job WHERE active)",
        "EXISTS (SELECT 1 FROM net.http_request_queue)",
        "private.closure_binding_v5() IS NOT NULL",
        "private.closure_erasure_binding_v5() IS NOT NULL",
        "private.data_export_policy_binding() IS NOT NULL",
    ]
    if before:
        conditions.extend((
            f"private.closure_source_digest_v5() IS DISTINCT FROM '{BASE_SOURCE}'",
            f"private.closure_erasure_program_digest_v5() IS DISTINCT FROM '{BASE_ERASURE}'",
            f"private.closure_schema_digest_v5_139() IS DISTINCT FROM '{BASE_SCHEMA}'",
        ))
    for signature, old, new in FUNCTIONS:
        digest = old if before else new
        conditions.append(f"md5((SELECT p.prosrc FROM pg_proc p WHERE p.oid='{signature}'::regprocedure)) IS DISTINCT FROM '{digest}'")
    check = " OR\n    ".join(conditions)
    return f"DO $lab$ BEGIN IF {check} THEN RAISE EXCEPTION '{label}'; END IF; END $lab$"


def build() -> tuple[str, str]:
    forward = ["BEGIN", "SET LOCAL statement_timeout='30s'", "SET LOCAL lock_timeout='5s'", lab_guard("LAB_REVIEW_SQL_WRONG_TARGET_OR_PREIMAGE", True)]
    for path, digest, definition_count in SOURCES:
        parts = list(split(pinned_text(path, digest)))
        if len(parts) != definition_count + 5 or "SOURCE_ONLY" not in parts[0].upper():
            raise RuntimeError(f"unexpected candidate statement structure: {path}")
        if parts[1].strip().upper() != "BEGIN" or parts[-1].strip().upper() != "COMMIT":
            raise RuntimeError(f"unexpected candidate transaction: {path}")
        forward.extend(parts[2:-1])
    forward.append("SELECT private.closure_source_digest_v5() AS source_digest, private.closure_erasure_program_digest_v5() AS erasure_digest, private.closure_schema_digest_v5_139() AS schema_digest")
    forward.append("COMMIT")

    reverse = ["BEGIN", "SET LOCAL statement_timeout='30s'", "SET LOCAL lock_timeout='5s'", lab_guard("LAB_REVIEW_SQL_ROLLBACK_WRONG_TARGET", False)]
    for path, digest in ORIGINALS:
        parts = list(split(pinned_text(path, digest)))
        if len(parts) != 1 or not parts[0].lstrip().upper().startswith("CREATE OR REPLACE FUNCTION"):
            raise RuntimeError(f"unexpected rollback definition: {path}")
        reverse.extend(parts)
    for signature, old, _ in FUNCTIONS:
        reverse.append(f"DO $post$ BEGIN IF md5((SELECT p.prosrc FROM pg_proc p WHERE p.oid='{signature}'::regprocedure)) IS DISTINCT FROM '{old}' THEN RAISE EXCEPTION 'LAB_REVIEW_SQL_ROLLBACK_POSTIMAGE: {signature}'; END IF; END $post$")
    reverse.append(f"DO $digest$ BEGIN IF private.closure_source_digest_v5() IS DISTINCT FROM '{BASE_SOURCE}' OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '{BASE_ERASURE}' OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '{BASE_SCHEMA}' THEN RAISE EXCEPTION 'LAB_REVIEW_SQL_ROLLBACK_DIGEST'; END IF; END $digest$")
    reverse.append("COMMIT")
    return ";\n\n".join(forward) + ";\n", ";\n\n".join(reverse) + ";\n"


def main() -> None:
    forward, reverse = build()
    parse_sql(forward)
    parse_sql(reverse)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for name, sql in (
        ("hosted_lab_review_sql_c01_p01_p02.sql", forward),
        ("hosted_lab_review_sql_c01_p01_p02_rollback.sql", reverse),
    ):
        destination = OUTPUT / name
        destination.write_text(sql, encoding="utf-8", newline="\n")
        print(f"{destination} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
