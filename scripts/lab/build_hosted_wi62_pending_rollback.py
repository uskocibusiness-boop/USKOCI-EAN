"""Prepare the LAB-only WI-62 reverse against the retired-V1 R10 inventory."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split

from build_hosted_v1_r10_probe import ROOT, RETIRED


SOURCE = ROOT / "scripts/sql/wi62_taxonomy_pending_retirement_20261210.rollback.sql"
SOURCE_SHA256 = "aff6d47aa08ce9de3b3594cdb34a0584d2e6bc3af9d2068351108a974683d4f4"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite generated SQL")
    source = SOURCE.read_bytes()
    if hashlib.sha256(source).hexdigest() != SOURCE_SHA256:
        raise SystemExit("WI-62 rollback source changed")
    statements = list(split(source.decode("utf-8")))
    if (len(statements) != 30 or not statements[0].startswith("DO $source_only$")
            or statements[1].lower() != "begin" or statements[-1].lower() != "commit"
            or not statements[2].startswith("do $preflight$")
            or not statements[-2].startswith("do $postflight$")):
        raise SystemExit("WI-62 rollback source shape changed")
    for index in (18, 19):
        body = statements[index]
        for signature in RETIRED:
            token = "'" + signature + "',"
            if body.count(token) != 1:
                raise SystemExit(f"WI-62 rollback R10 inventory changed: {signature}")
            body = body.replace(token, "", 1)
        if index == 18:
            if body.count("having count(*)=147") != 1:
                raise SystemExit("WI-62 rollback R10 inventory count changed")
            body = body.replace("having count(*)=147", "having count(*)=143")
        statements[index] = body

    guard = """DO $lab_wi62_reverse$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR (SELECT count(*) FROM private.closure_dataset_catalog_v5) <> 15
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 126
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
  OR md5(pg_get_functiondef('private.closure_source_digest_v5()'::regprocedure)) IS DISTINCT FROM 'f290de02aeb811cb26ffe6196f1e333b'
  OR md5(pg_get_functiondef('private.closure_erasure_program_digest_v5()'::regprocedure)) IS DISTINCT FROM '24bd95224ca8271551dab7810cf12f9f'
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_WI62_REVERSE_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_wi62_reverse$"""
    post = """DO $lab_wi62_reverse_post$ BEGIN
 IF (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 127
  OR to_regclass('private.work_taxonomy_pending_reviews_v1') IS NULL
  OR to_regclass('private.work_taxonomy_pending_control_v1') IS NULL
  OR to_regprocedure('private.taxonomy_pending_saved_event_v1()') IS NULL
  OR to_regprocedure('private.taxonomy_reconcile_pending_reviews_v1(integer)') IS NULL
  OR private.closure_source_digest_v5() IS NULL
  OR private.closure_erasure_program_digest_v5() IS NULL
 THEN RAISE EXCEPTION 'LAB_WI62_REVERSE_INCOMPLETE'; END IF;
END $lab_wi62_reverse_post$"""
    sql = ";\n\n".join([
        "BEGIN", "SET LOCAL statement_timeout='120s'", "SET LOCAL lock_timeout='5s'",
        guard, *statements[2:-1], post, "COMMIT",
    ]) + ";\n"
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
