"""Compose one LAB-only native V1 retirement with a full R10 inventory rewrite.

This is a pinned rehearsal generator, not a fresh-project installer or a DEV
promotion script. It never connects to a database and never removes a source
candidate's SOURCE_ONLY fence in place.
"""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split


ROOT = Path(__file__).resolve().parents[2]
SOURCES = (
    ("supabase/schema/current/private.closure_source_digest_v5__0302598a6c3a0e57.sql",
     "2ba66cbcd68e4c3acb1a30871f9a2f7c7a229454157068c698a219ea8a2a118f"),
    ("supabase/schema/current/private.closure_erasure_program_digest_v5__ecfeca44824413de.sql",
     "ab255063153bde8032d2114a273865264e61b1c16cd0146dabb03f7c8d628c8e"),
)
RETIRED = (
    "public.rpc_taxonomy_approve_admission(uuid,text,text)",
    "public.rpc_taxonomy_prepare_admission_service(uuid,uuid,text,uuid,jsonb)",
    "public.rpc_taxonomy_commit_admission_service(uuid)",
    "public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)",
)
RETIREMENT = "scripts/sql/taxonomy_v1_triage_retirement_20261211.candidate.sql"
RETIREMENT_SHA256 = "92521833b22cf047ca3efc1ac20fafd770eabdd3d033ad3ef946beb05c5afe84"
BASELINE_SHA256 = "d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d"


def pinned(path: str, expected_sha: str) -> str:
    data = (ROOT / path).read_bytes()
    if hashlib.sha256(data).hexdigest() != expected_sha:
        raise SystemExit(f"Pinned source changed: {path}")
    return data.decode("utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite generated SQL")

    candidate = list(split(pinned(RETIREMENT, RETIREMENT_SHA256)))
    if (len(candidate) != 23 or not candidate[0].startswith("DO $source_only$")
            or candidate[1] != "BEGIN" or not candidate[2].startswith("DO $pre$")
            or not candidate[-2].startswith("DO $post$") or candidate[-1] != "COMMIT"):
        raise SystemExit("Unexpected V1 retirement shape")

    rewritten = []
    for path, sha in SOURCES:
        source = pinned(path, sha)
        for signature in RETIRED:
            token = "'" + signature + "',"
            if source.count(token) != 1:
                raise SystemExit(f"R10 signature is not unique in {path}: {signature}")
            source = source.replace(token, "", 1)
        if "closure_source_digest_v5" in path:
            if source.count("having count(*)=147") != 1:
                raise SystemExit("R10 source inventory count changed")
            source = source.replace("having count(*)=147", "having count(*)=143")
        if len(list(split(source))) != 1:
            raise SystemExit(f"R10 definition shape changed: {path}")
        rewritten.append(source.strip().removesuffix(";"))

    guard = f"""DO $lab_r10$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage=7 AND source_sha256='{BASELINE_SHA256}')
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR md5(pg_get_functiondef('private.worker_ai_initial(uuid)'::regprocedure)) IS DISTINCT FROM '70dc67f07c511a5f6a50395424ff8fbf'
  OR md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure)) IS DISTINCT FROM '93a9cc569b82380081a44ab1a21ef55e'
  OR md5(pg_get_functiondef('private.closure_source_digest_v5()'::regprocedure)) IS DISTINCT FROM '78f2a63e5594ad5feb30265d04e8a33e'
  OR md5(pg_get_functiondef('private.closure_erasure_program_digest_v5()'::regprocedure)) IS DISTINCT FROM '54105411b9d605f3e0b071ed0e0b635f'
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'd50ecf71641317b20fedb40b4b0ff478220b534f3e7dbf04c1af93de7785741a'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM 'bdb6c5fd9bc3761108ff5e52b5a6bf85e6c1d1136f90a53032db08985a234ce0'
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_R10_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_r10$"""
    post = """DO $lab_r10_post$ BEGIN
 IF private.closure_source_digest_v5() IS NULL
  OR private.closure_erasure_program_digest_v5() IS NULL
  OR to_regclass('private.work_taxonomy_turn_hints_resolved_v1') IS NOT NULL
  OR to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NOT NULL
 THEN RAISE EXCEPTION 'LAB_R10_RETIREMENT_INCOMPLETE'; END IF;
END $lab_r10_post$"""
    sql = ";\n\n".join([
        "BEGIN", "SET LOCAL statement_timeout='120s'", "SET LOCAL lock_timeout='5s'",
        guard, *candidate[2:-2], *rewritten, candidate[-2], post, "COMMIT",
    ]) + ";\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
