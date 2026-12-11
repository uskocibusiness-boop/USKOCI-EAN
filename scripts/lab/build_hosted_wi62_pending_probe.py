"""Compose the pinned WI-62 pending-review retirement after the LAB V1 cutover."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split

from build_hosted_v1_r10_probe import ROOT, RETIRED


SOURCE = ROOT / "scripts/sql/wi62_taxonomy_pending_retirement_20261210.candidate.sql"
SOURCE_SHA256 = "9a1b735d28fdfde5042c355c00bb4f8c3f9f4f09de78d5fc785db850885f49eb"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite generated SQL")
    source = SOURCE.read_bytes()
    if hashlib.sha256(source).hexdigest() != SOURCE_SHA256:
        raise SystemExit("WI-62 source changed")
    statements = list(split(source.decode("utf-8")))
    if (len(statements) != 19 or not statements[0].startswith("DO $source_only$")
            or statements[1].lower() != "begin" or statements[-1].lower() != "commit"
            or not statements[2].startswith("do $preflight$")
            or not statements[-2].startswith("do $postflight$")):
        raise SystemExit("WI-62 source shape changed")

    pre = statements[2]
    for old, new in (
        ("78f2a63e5594ad5feb30265d04e8a33e", "f175e498d73f575cb7049ce3596ddb38"),
        ("54105411b9d605f3e0b071ed0e0b635f", "01e693496bb99aac389b356ee547e8df"),
    ):
        if pre.count(old) != 1:
            raise SystemExit(f"WI-62 R10 preimage changed: {old}")
        pre = pre.replace(old, new)
    statements[2] = pre

    for index in (11, 12):
        body = statements[index]
        for signature in RETIRED:
            token = "'" + signature + "',"
            if body.count(token) != 1:
                raise SystemExit(f"WI-62 R10 inventory changed: {signature}")
            body = body.replace(token, "", 1)
        if index == 11:
            if body.count("having count(*)=145") != 1:
                raise SystemExit("WI-62 R10 inventory count changed")
            body = body.replace("having count(*)=145", "having count(*)=141")
        statements[index] = body

    guard = """DO $lab_wi62$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR (SELECT count(*) FROM private.closure_dataset_catalog_v5) <> 15
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 127
  OR private.closure_source_digest_v5() IS DISTINCT FROM '7b72c00b91c34776cb42ea729a1bb00efd346805d5b7871af67d43e9884ad528'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '33846ffaf8adeda802f413759620d4910443fa286fe25ce3c078fde697a2862d'
  OR to_regprocedure('private.taxonomy_risk_triage_v1(text)') IS NOT NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_WI62_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_wi62$"""
    sql = ";\n\n".join([
        "BEGIN", "SET LOCAL statement_timeout='120s'", "SET LOCAL lock_timeout='5s'",
        guard, *statements[2:-1], "COMMIT",
    ]) + ";\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
