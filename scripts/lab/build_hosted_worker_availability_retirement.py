"""Compose the two fenced Worker availability retirements for the exact hosted LAB."""

from __future__ import annotations

import hashlib
from pathlib import Path

from pglast import parse_sql


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT.parent / "USKOCI-DEV-REFERENCE-20261211/generated/hosted_lab_worker_availability_retirement.sql"
SOURCES = (
    (
        "scripts/sql/worker_legacy_availability_rpc_retirement_20261211.candidate.sql",
        "9e88e0f3ee875a3407dc73f02d3d1489a10f9a29691f3b1524f7d61dc46c7a6b",
        "WORKER_AVAILABILITY_RPC_RETIREMENT_SOURCE_ONLY",
    ),
    (
        "scripts/sql/worker_availability_future_helper_retirement_20261211.candidate.sql",
        "3401f775452767c3266dce662c991f56ab2183a68d74351de77a4b39c3699994",
        "WORKER_AVAILABILITY_FUTURE_RETIREMENT_SOURCE_ONLY",
    ),
)

SOURCE_DIGEST = "d01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384"
ERASURE_DIGEST = "92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add"
SCHEMA_DIGEST = "a2c8a02d236d44e578f39b4b76343de32445f2e167f725e4272817e58e11310a"


def checks(routines: int, label: str) -> str:
    return f"""
DO ${label}$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
                 WHERE project_ref='fvyqqudqvizjrxaflhex')
    OR (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')) <> {routines}
    OR private.closure_source_digest_v5() IS DISTINCT FROM '{SOURCE_DIGEST}'
    OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '{ERASURE_DIGEST}'
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM '{SCHEMA_DIGEST}'
  THEN RAISE EXCEPTION 'LAB_WORKER_AVAILABILITY_{label.upper()}'; END IF;
END ${label}$;
"""


def main() -> None:
    parts = []
    for name, expected_sha, fence in SOURCES:
        source = (ROOT / name).read_bytes()
        actual = hashlib.sha256(source).hexdigest()
        assert actual == expected_sha, f"candidate changed: {name} {actual}"
        body = source.decode("utf-8-sig")
        lines = body.splitlines(keepends=True)
        fence_lines = [i for i, line in enumerate(lines) if fence in line]
        assert len(fence_lines) == 1
        del lines[fence_lines[0]]
        body = "".join(lines)
        assert body.count("BEGIN;\n") == 1 and body.count("COMMIT;") == 1
        body = body.replace("BEGIN;\n", "", 1).rsplit("COMMIT;", 1)[0]
        assert fence not in body
        parts.append(body)
    sql = (
        "-- Exact LAB-only composition. Source candidates remain intentionally fenced.\n"
        + checks(762, "pre")
        + "\n".join(parts)
        + checks(757, "post")
        + "\nDO $absence$ BEGIN\n"
        + " IF to_regprocedure('public.rpc_get_worker_availability()') IS NOT NULL\n"
        + " OR to_regprocedure('public.rpc_save_worker_availability(text,jsonb)') IS NOT NULL\n"
        + " OR to_regprocedure('private.worker_availability_document(uuid)') IS NOT NULL\n"
        + " OR to_regprocedure('private.availability_is_future(text,timestamptz,timestamptz,timestamptz)') IS NOT NULL\n"
        + " OR to_regprocedure('private.worker_dispatch_time_admitted(uuid,uuid)') IS NOT NULL\n"
        + " THEN RAISE EXCEPTION 'LAB_WORKER_AVAILABILITY_NOT_RETIRED'; END IF;\n"
        + "END $absence$;\n"
    )
    assert len(parse_sql(sql)) == 12, len(parse_sql(sql))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(sql, encoding="utf-8")
    print(f"sql_sha256={hashlib.sha256(sql.encode()).hexdigest()}")
    print(f"statements={len(parse_sql(sql))}")
    print(f"output={OUT}")


if __name__ == "__main__":
    main()
