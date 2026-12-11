"""Prepare the reviewed Worker V2 source-only candidate for isolated LAB proof.

The original candidate stays fenced. The generated SQL is LAB-only; its native
postflight does not establish R10/DEV/release qualification.
"""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split


SOURCE_SHA256 = "34b06bda2b62da3e0ab1a8c89fc81caf1b78edf14833391be89cb74b72127438"
BASELINE_SHA256 = "d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite existing output")
    source = args.candidate.read_bytes()
    if hashlib.sha256(source).hexdigest() != SOURCE_SHA256:
        raise SystemExit("Worker source changed; review required")
    statements = list(split(source.decode("utf-8")))
    if (len(statements) != 22 or not statements[0].startswith("DO $source_only$")
        or statements[1] != "BEGIN" or statements[-1] != "COMMIT"
        or not statements[2].startswith("DO $preimage$")
        or not statements[20].startswith("DO $worker_integrated_postflight$")):
        raise SystemExit("Unexpected Worker source shape")
    guard = f"""DO $lab_worker$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage=7 AND source_sha256='{BASELINE_SHA256}')
    OR (SELECT count(*) FROM private.work_taxonomy_categories
      WHERE state='ESTABLISHED') <> 369
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_WORKER_V2_WRONG_TARGET_OR_BASELINE'; END IF;
END $lab_worker$;"""
    sql = "\n\n".join((
        "-- LAB-only native Worker V2 probe; original SOURCE_ONLY candidate remains fenced.",
        "-- Exact source SHA256: " + SOURCE_SHA256,
        "BEGIN;", "SET LOCAL statement_timeout='120s';", "SET LOCAL lock_timeout='5s';",
        guard, ";\n\n".join(statements[2:-1]) + ";", "COMMIT;",
    )) + "\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
