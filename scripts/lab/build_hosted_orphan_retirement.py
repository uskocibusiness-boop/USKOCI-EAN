"""Generate pinned LAB-only retirement/rollback of orphan V1 routines."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql, split


ROOT = Path(__file__).resolve().parents[2]
SPECS = {
    ("grammar", False): ("taxonomy_legacy_grammar_retirement_20261211.candidate.sql",
                         "73c7b0d3e7b76fbaab19f69eb25823280324c71638b4984db22d713b777eb102", 7),
    ("grammar", True): ("taxonomy_legacy_grammar_retirement_20261211.rollback.sql",
                        "77d0432bcbeb94b9d1caf0b91aa3ccb5bdde4741c9fee82b6066933a509452eb", 11),
    ("capability", False): ("taxonomy_legacy_capability_tier_retirement_20261211.candidate.sql",
                            "6fb806745201a07891ef901e516278aafb23daf60b884d83c01d8606968efee9", 7),
    ("capability", True): ("taxonomy_legacy_capability_tier_retirement_20261211.rollback.sql",
                           "dd3a620a06b40afc4b94e02c6aab5ab16b74ee195e34eb3f739c49d5721b933f", 11),
    ("saved_remote", False): ("worker_saved_remote_only_orphan_retirement_20261211.candidate.sql",
                              "2da50b69aacb226259a59ad2365ae19231aaf643868cad51c34e8b58ff426bad", 6),
    ("saved_remote", True): ("worker_saved_remote_only_orphan_retirement_20261211.rollback.sql",
                             "a159294d1783e30971bdb2fc78622646cb649d0b5df07a3e8d719cc988a96a43", 8),
}
TARGETS = {
    "grammar": ("private.taxonomy_ai_claim_review_v1(text,jsonb)",
                "private.taxonomy_natural_task_preview_v1(text)"),
    "capability": ("private.taxonomy_capability_tier_v1(uuid,integer,uuid)",
                   "private.taxonomy_capability_tier_inherited_v1(uuid,integer,uuid)"),
    "saved_remote": ("private.worker_saved_remote_only_v1(uuid)",),
}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kind", choices=sorted(TARGETS), required=True)
    parser.add_argument("--reverse", action="store_true")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite generated SQL")
    name, sha, count = SPECS[args.kind, args.reverse]
    data = (ROOT / "scripts/sql" / name).read_bytes()
    if hashlib.sha256(data).hexdigest() != sha:
        raise SystemExit("Pinned orphan source changed")
    statements = list(split(data.decode("utf-8")))
    if (len(statements) != count or not statements[0].startswith("DO $source_only$")
            or statements[1].upper() != "BEGIN" or statements[-1].upper() != "COMMIT"):
        raise SystemExit("Orphan source shape changed")
    presence = " IS NULL" if not args.reverse else " IS NOT NULL"
    targets = " OR ".join(f"to_regprocedure('{sig}'){presence}" for sig in TARGETS[args.kind])
    guard = f"""DO $lab_orphan$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 126
  OR private.closure_source_digest_v5() IS DISTINCT FROM 'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
  OR {targets}
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_ORPHAN_WRONG_TARGET_OR_PREREQUISITE'; END IF;
END $lab_orphan$"""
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
