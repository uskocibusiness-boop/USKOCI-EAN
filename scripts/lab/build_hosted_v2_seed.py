"""Build an isolated-LAB V2 catalog seed from the pinned source candidate.

This does not promote the source-only candidate to DEV/production. The LAB has
no accounts or business records; R10 certification follows the full cleanup.
"""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split


CANDIDATE_SHA256 = "1bbc65f5fcac1749e6e7e1637ee5a149cfe93775578306cd9e79943378367e69"
SEED_SHA256 = "693fd5373ccb9bfbc5fc4c3db3bd690f78fdd3374484cf4fca56958db29a2aad"
BASELINE_SHA256 = "d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d"


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--seed", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if digest(args.candidate) != CANDIDATE_SHA256 or digest(args.seed) != SEED_SHA256:
        raise SystemExit("Catalog source changed; review again before LAB use")
    if args.output.exists():
        raise SystemExit("Refusing to overwrite existing SQL")
    statements = list(split(args.candidate.read_text(encoding="utf-8")))
    if (len(statements) != 10 or not statements[0].startswith("DO $source_only$")
        or statements[1] != "BEGIN" or not statements[2].startswith("SET LOCAL lock_timeout")
        or not statements[3].startswith("DO $preflight$") or statements[-1] != "COMMIT"):
        raise SystemExit("Unexpected candidate structure")
    lab_guard = f"""DO $lab_seed$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress
       WHERE stage=7 AND source_sha256='{BASELINE_SHA256}')
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
    OR EXISTS (SELECT 1 FROM private.work_taxonomy_categories)
    OR EXISTS (SELECT 1 FROM private.work_taxonomy_control)
  THEN RAISE EXCEPTION 'LAB_V2_SEED_PRECHECK_FAILED'; END IF;
END $lab_seed$;"""
    postflight = """DO $lab_seed_post$ BEGIN
  IF (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE node_kind='ROOT' AND state='ESTABLISHED') <> 1
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE node_kind='GROUP' AND state='ESTABLISHED') <> 45
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE node_kind='SERVICE' AND state='ESTABLISHED') <> 323
    OR (SELECT count(*) FROM private.work_taxonomy_control WHERE singleton AND NOT auto_registration_enabled) <> 1
  THEN RAISE EXCEPTION 'LAB_V2_SEED_POSTCHECK_FAILED'; END IF;
END $lab_seed_post$;"""
    sql = "\n\n".join((
        "-- LAB-only reviewed catalog probe; source candidate SHA256 " + CANDIDATE_SHA256,
        "-- SOURCE_ONLY fence remains intact in the original candidate.",
        "BEGIN;", "SET LOCAL statement_timeout='120s';", "SET LOCAL lock_timeout='5s';",
        lab_guard,
        "INSERT INTO private.work_taxonomy_control DEFAULT VALUES;",
        ";\n\n".join(statements[3:-1]) + ";",
        postflight, "COMMIT;",
    )) + "\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={digest(args.output)} output={args.output}")


if __name__ == "__main__":
    main()
