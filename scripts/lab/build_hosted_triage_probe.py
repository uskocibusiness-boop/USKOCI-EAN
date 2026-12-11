"""Prepare the pinned taxonomy semantic-cleanup candidate for isolated LAB proof."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split


SPECS = {
    "semantic_cleanup": ("c548a844bfb6454b0fa4d4cb176ef8eed38955c171e225dc1c9700e1b0bdb730", 9, "$postflight$"),
    "v1_retirement": ("92521833b22cf047ca3efc1ac20fafd770eabdd3d033ad3ef946beb05c5afe84", 23, "$post$"),
}
BASELINE_SHA256 = "d761d5258ee46a9511a7bea532e741fba8601b209686e2ecdf98744981e9236d"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--kind", choices=tuple(SPECS), default="semantic_cleanup")
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite existing output")
    source = args.candidate.read_bytes()
    source_sha, expected_count, post_tag = SPECS[args.kind]
    if hashlib.sha256(source).hexdigest() != source_sha:
        raise SystemExit("Taxonomy source changed; review required")
    statements = list(split(source.decode("utf-8")))
    if (len(statements) != expected_count or not statements[0].startswith("DO $source_only$")
        or statements[1] != "BEGIN" or statements[-1] != "COMMIT"
        or not statements[2].startswith("DO $pre$")
        or not statements[-2].startswith("DO " + post_tag)):
        raise SystemExit("Unexpected taxonomy source shape")
    prior_triage = ("OR md5(pg_get_functiondef('private.taxonomy_risk_triage_v1(text)'::regprocedure))\n"
                    "       IS DISTINCT FROM '93a9cc569b82380081a44ab1a21ef55e'"
                    if args.kind == "v1_retirement" else "")
    guard = f"""DO $lab_triage$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> 7
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage=7 AND source_sha256='{BASELINE_SHA256}')
    OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
    OR md5(pg_get_functiondef('private.worker_ai_initial(uuid)'::regprocedure))
       IS DISTINCT FROM '70dc67f07c511a5f6a50395424ff8fbf'
    OR to_regprocedure('private.worker_remote_review_ready_v1(jsonb)') IS NOT NULL
    {prior_triage}
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_TRIAGE_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_triage$;"""
    sql = "\n\n".join((
        "-- LAB-only native taxonomy probe; original SOURCE_ONLY candidate remains fenced.",
        "-- Exact source SHA256: " + source_sha,
        "BEGIN;", "SET LOCAL statement_timeout='120s';", "SET LOCAL lock_timeout='5s';",
        guard, ";\n\n".join(statements[2:-1]) + ";", "COMMIT;",
    )) + "\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
