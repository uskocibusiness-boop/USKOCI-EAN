"""Prepare an exact, LAB-only reverse of the Worker/V1/R10 rehearsal."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split

from build_hosted_v1_r10_probe import BASELINE_SHA256, ROOT, SOURCES, pinned


ROLLBACKS = (
    ("scripts/sql/worker_v2_review_activation_integrated_20261211.rollback.sql",
     "134549791477c5e6f686826c1b67a1252631f77196cf1e87156d094600d83d1a", 21),
    ("scripts/sql/taxonomy_v1_triage_retirement_20261211.rollback.sql",
     "f74eeb177eece7af6b0853ba4041a99ce3f02f6bb9f9e361655fbc9ec6e908ac", 82),
)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite generated SQL")
    sections = []
    for path, sha, count in ROLLBACKS:
        statements = list(split(pinned(path, sha)))
        if (len(statements) != count or not statements[0].startswith("DO $source_only$")
                or statements[1] != "BEGIN" or statements[-1] != "COMMIT"):
            raise SystemExit(f"Rollback source shape changed: {path}")
        sections.append(statements[2:-1])
    originals = []
    for path, sha in SOURCES:
        statements = list(split(pinned(path, sha)))
        if len(statements) != 1:
            raise SystemExit(f"R10 source shape changed: {path}")
        originals.extend(statements)

    guard = f"""DO $lab_reverse$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage=7 AND source_sha256='{BASELINE_SHA256}')
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR to_regclass('private.work_taxonomy_turn_hints_resolved_v1') IS NOT NULL
  OR to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NOT NULL
  OR to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NOT NULL
  OR md5(pg_get_functiondef('private.closure_source_digest_v5()'::regprocedure)) IS DISTINCT FROM 'f175e498d73f575cb7049ce3596ddb38'
  OR md5(pg_get_functiondef('private.closure_erasure_program_digest_v5()'::regprocedure)) IS DISTINCT FROM '01e693496bb99aac389b356ee547e8df'
  OR private.closure_source_digest_v5() IS DISTINCT FROM '464a69543d4a854bc6702394870e48fdfde9427cef4922e887d65fb32f6a6131'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM 'ad1588e3bbb6d628c4670cafa7e74641f409946c8732ad3324bd4f9146be450b'
  OR private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_R10_REVERSE_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_reverse$"""
    post = """DO $lab_reverse_post$ BEGIN
 IF md5(pg_get_functiondef('private.closure_source_digest_v5()'::regprocedure)) IS DISTINCT FROM '78f2a63e5594ad5feb30265d04e8a33e'
  OR md5(pg_get_functiondef('private.closure_erasure_program_digest_v5()'::regprocedure)) IS DISTINCT FROM '54105411b9d605f3e0b071ed0e0b635f'
  OR private.closure_source_digest_v5() IS NULL OR private.closure_erasure_program_digest_v5() IS NULL
  OR to_regclass('private.work_taxonomy_turn_hints_resolved_v1') IS NULL
  OR to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NULL
  OR to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NULL
 THEN RAISE EXCEPTION 'LAB_R10_REVERSE_INCOMPLETE'; END IF;
END $lab_reverse_post$"""
    sql = ";\n\n".join([
        "BEGIN", "SET LOCAL statement_timeout='120s'", "SET LOCAL lock_timeout='5s'",
        guard, *sections[0], *originals, *sections[1], post, "COMMIT",
    ]) + ";\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
