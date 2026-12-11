"""Generate guarded LAB reference rows for the closure dataset catalog."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from pglast import parse_sql


SOURCE = Path(__file__).with_name("closure_dataset_catalog_reference_20261211.json")
SOURCE_SHA256 = "1cadb55acad2da7944025bc72ca6c81490df5ac56cc2d8964b48533a1767d0e4"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Refusing to overwrite generated SQL")
    source = SOURCE.read_bytes()
    if hashlib.sha256(source).hexdigest() != SOURCE_SHA256:
        raise SystemExit("Closure reference source changed")
    rows = json.loads(source)
    if (len(rows) != 15 or sum(len(row["relations"]) for row in rows) != 127
            or len({row["data_class"] for row in rows}) != 15
            or sum("private.work_taxonomy_pending_reviews_v1" in row["relations"] for row in rows) != 1):
        raise SystemExit("Closure reference shape changed")
    literal = json.dumps(rows, ensure_ascii=False, separators=(",", ":")).replace("'", "''")
    sql = f"""BEGIN;
DO $lab_reference$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'fvyqqudqvizjrxaflhex'
  OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
  OR (SELECT count(*) FROM private.closure_dataset_catalog_v5) <> 0
  OR (SELECT count(*) FROM private.work_taxonomy_categories WHERE state='ESTABLISHED') <> 369
  OR to_regclass('private.work_taxonomy_pending_reviews_v1') IS NULL
  OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
 THEN RAISE EXCEPTION 'LAB_CLOSURE_REFERENCE_WRONG_TARGET_OR_NOT_EMPTY'; END IF;
END $lab_reference$;
DO $lab_relations$ DECLARE payload jsonb := '{literal}'::jsonb; BEGIN
 IF jsonb_array_length(payload) <> 15
  OR (SELECT sum(jsonb_array_length(x->'relations')) FROM jsonb_array_elements(payload) x) <> 127
  OR EXISTS(SELECT 1 FROM jsonb_array_elements(payload) x
   CROSS JOIN LATERAL jsonb_array_elements_text(x->'relations') r(rel)
   WHERE to_regclass(r.rel) IS NULL)
 THEN RAISE EXCEPTION 'LAB_CLOSURE_REFERENCE_RELATION_MISMATCH'; END IF;
END $lab_relations$;
INSERT INTO private.closure_dataset_catalog_v5(data_class,relations)
SELECT x->>'data_class', ARRAY(SELECT jsonb_array_elements_text(x->'relations'))
FROM jsonb_array_elements('{literal}'::jsonb) x;
DO $lab_reference_post$ BEGIN
 IF (SELECT count(*) FROM private.closure_dataset_catalog_v5) <> 15
  OR (SELECT sum(cardinality(relations)) FROM private.closure_dataset_catalog_v5) <> 127
  OR (SELECT count(*) FROM private.closure_dataset_catalog_v5
    WHERE 'private.work_taxonomy_pending_reviews_v1'=ANY(relations)) <> 1
 THEN RAISE EXCEPTION 'LAB_CLOSURE_REFERENCE_POSTIMAGE_MISMATCH'; END IF;
END $lab_reference_post$;
COMMIT;
"""
    parse_sql(sql)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(sql, encoding="utf-8", newline="\n")
    print(f"bytes={args.output.stat().st_size} sha256={hashlib.sha256(sql.encode()).hexdigest()}")


if __name__ == "__main__":
    main()
