"""Stage a guarded DEV-schema preimage replay for the dedicated hosted LAB.

This produces SQL files outside the repository. It never connects to Supabase.
The output is an intermediate baseline, not the cleaned final installer.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from pglast import parse_sql, split


LAB_REF = "fvyqqudqvizjrxaflhex"
APP_SCHEMAS = ("public", "private", "rls_private")
ALLOWED_NONEMPTY = (
    "private.ai_production_admission_v1",
    "private.ai_test_budget_v5",
    "private.connection_policy_versions",
    "private.location_market_configs",
    "private.work_taxonomy_aliases",
    "private.work_taxonomy_categories",
    "private.work_taxonomy_category_modes",
    "private.work_taxonomy_control",
    "private.work_taxonomy_review_outbox_control_v1",
)
LAB_PREIMAGE_FUNCTION_DIGEST = "2e665cd659d2fbb6a0762b145fbbb216"


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def lab_guard(source_sha: str, stage: int) -> str:
    previous = stage - 1
    empty = """
  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname IN ('public','private','rls_private')
      AND c.relkind IN ('r','p','v','m','f','S','c')
      AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass
        AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  ) OR EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN ('public','private','rls_private')
      AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass
        AND d.objid=p.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
  ) THEN RAISE EXCEPTION 'LAB_REPLAY_TARGET_NOT_EMPTY'; END IF;""" if stage == 1 else ""
    return f"""DO $lab_guard$ BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM '{LAB_REF}'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR (SELECT count(*) FROM uskoci_lab.replay_progress) <> {previous}
    OR ({previous} > 0 AND NOT EXISTS (
      SELECT 1 FROM uskoci_lab.replay_progress
      WHERE stage = {previous} AND source_sha256 = '{source_sha}'
    ))
    OR EXISTS (SELECT 1 FROM uskoci_lab.replay_progress WHERE stage = {stage})
  THEN RAISE EXCEPTION 'LAB_REPLAY_WRONG_TARGET_OR_ORDER'; END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  THEN RAISE EXCEPTION 'LAB_REPLAY_EXTERNAL_STATE_CHANGED'; END IF;{empty}
END $lab_guard$;"""


def cleanup_sql(source_sha: str) -> str:
    values = ",\n    ".join("('" + name + "')" for name in ALLOWED_NONEMPTY)
    return f"""-- LAB ONLY. Controlled removal of the obsolete application schema.
-- Source preimage SHA256: {source_sha}
-- The auth/storage hooks below are application-owned and must be restored by replay.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';
DO $preflight$ DECLARE item record; v_count bigint; BEGIN
  IF current_user <> 'postgres' OR current_database() <> 'postgres'
    OR (SELECT project_ref FROM uskoci_lab.environment_marker LIMIT 1) IS DISTINCT FROM '{LAB_REF}'
    OR (SELECT purpose FROM uskoci_lab.environment_marker LIMIT 1)
       IS DISTINCT FROM 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION'
    OR EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
    OR EXISTS (SELECT 1 FROM net._http_response)
    OR EXISTS (SELECT 1 FROM net.http_request_queue)
  THEN RAISE EXCEPTION 'LAB_CLEANUP_PRECHECK_FAILED'; END IF;
  IF (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p')) <> 168
    OR (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname IN ('public','private','rls_private') AND p.prokind IN ('f','p')) <> 718
  THEN RAISE EXCEPTION 'LAB_CLEANUP_CATALOG_DRIFT'; END IF;
  IF (SELECT md5(string_agg(md5(pg_get_functiondef(p.oid)),''
                ORDER BY md5(pg_get_functiondef(p.oid))))
      FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname IN ('public','private','rls_private') AND p.prokind IN ('f','p'))
       IS DISTINCT FROM '{LAB_PREIMAGE_FUNCTION_DIGEST}'
  THEN RAISE EXCEPTION 'LAB_CLEANUP_FUNCTION_PREIMAGE_DRIFT'; END IF;
  FOR item IN SELECT n.nspname,c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p') LOOP
    EXECUTE format('SELECT count(*) FROM %I.%I',item.nspname,item.relname) INTO v_count;
    IF v_count <> 0 AND NOT EXISTS (SELECT 1 FROM (VALUES
    {values}) allowed(name) WHERE allowed.name=item.nspname||'.'||item.relname)
    THEN RAISE EXCEPTION 'LAB_CLEANUP_NONREFERENCE_ROWS: %.%',item.nspname,item.relname; END IF;
  END LOOP;
END $preflight$;

-- A dropped application function also drops its dependent application hook on
-- auth.users or storage.objects. The stage replay restores the captured hooks.
ALTER ROLE authenticator RESET pgrst.db_pre_request;
DROP SCHEMA private CASCADE;
DROP SCHEMA IF EXISTS rls_private CASCADE;
DO $drop_public$ DECLARE item record; BEGIN
  FOR item IN SELECT c.relkind,c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relkind IN ('r','p','v','m','S','f')
      AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass
        AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e')
    ORDER BY CASE c.relkind WHEN 'v' THEN 1 WHEN 'm' THEN 1 WHEN 'r' THEN 2
             WHEN 'p' THEN 2 WHEN 'f' THEN 3 ELSE 4 END LOOP
    IF to_regclass(format('%I.%I','public',item.relname)) IS NOT NULL THEN
      EXECUTE format('DROP %s %I.%I CASCADE',
        CASE item.relkind WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW'
          WHEN 'S' THEN 'SEQUENCE' ELSE 'TABLE' END,'public',item.relname);
    END IF;
  END LOOP;
  FOR item IN SELECT p.oid,p.prokind,p.proname,pg_get_function_identity_arguments(p.oid) AS args
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'
      AND p.prokind IN ('f','p') AND NOT EXISTS (SELECT 1 FROM pg_depend d
        WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid
          AND d.refclassid='pg_extension'::regclass AND d.deptype='e') LOOP
    IF EXISTS (SELECT 1 FROM pg_proc WHERE oid=item.oid) THEN
      EXECUTE format('DROP %s %I.%I(%s) CASCADE',
        CASE WHEN item.prokind='p' THEN 'PROCEDURE' ELSE 'FUNCTION' END,
        'public',item.proname,item.args);
    END IF;
  END LOOP;
END $drop_public$;
CREATE TABLE uskoci_lab.replay_progress (
  stage integer PRIMARY KEY CHECK(stage > 0),
  source_sha256 text NOT NULL,
  completed_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
REVOKE ALL ON uskoci_lab.replay_progress FROM PUBLIC, anon, authenticated, service_role;
DO $postflight$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','private','rls_private') AND c.relkind IN ('r','p','v','m','S')
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass
           AND d.objid=c.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e'))
    OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname IN ('public','private','rls_private')
         AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass
           AND d.objid=p.oid AND d.refclassid='pg_extension'::regclass AND d.deptype='e'))
  THEN RAISE EXCEPTION 'LAB_CLEANUP_APPLICATION_OBJECT_REMAINS'; END IF;
END $postflight$;
COMMIT;
"""


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--max-bytes", type=int, default=450_000)
    args = parser.parse_args()
    source = args.source.resolve()
    output = args.output.resolve()
    if output.exists() and any(output.iterdir()):
        raise SystemExit("Refusing to overwrite nonempty output directory")
    if args.max_bytes < 210_000 or args.max_bytes > 800_000:
        raise SystemExit("Invalid chunk size")
    output.mkdir(parents=True, exist_ok=True)
    raw = source.read_bytes()
    source_sha = sha(raw)
    statements = list(split(raw.decode("utf-8")))
    expected = ["BEGIN", "SET LOCAL statement_timeout", "SET LOCAL lock_timeout",
                "SET LOCAL search_path", "SET LOCAL check_function_bodies", "DO $r01_admission$"]
    if not all(statements[i].startswith(prefix) for i, prefix in enumerate(expected)) or statements[-1] != "COMMIT":
        raise SystemExit("Unexpected R01 source envelope")
    body = statements[6:-1]
    chunks: list[list[str]] = []
    for statement in body:
        if not chunks or len(";\n".join(chunks[-1] + [statement]).encode("utf-8")) > args.max_bytes:
            chunks.append([])
        chunks[-1].append(statement)
    files = []
    cleanup = cleanup_sql(source_sha)
    parse_sql(cleanup)
    path = output / "00_lab_cleanup.sql"
    path.write_text(cleanup, encoding="utf-8", newline="\n")
    files.append({"name": path.name, "sha256": sha(path.read_bytes()), "bytes": path.stat().st_size})
    for index, chunk in enumerate(chunks, start=1):
        sql = "\n\n".join((
            f"-- LAB-only source preimage stage {index}/{len(chunks)}; source SHA256 {source_sha}",
            "BEGIN;",
            "SET LOCAL statement_timeout = '120s';",
            "SET LOCAL lock_timeout = '5s';",
            "SET LOCAL search_path = pg_catalog;",
            "SET LOCAL check_function_bodies = off;",
            lab_guard(source_sha, index),
            ";\n\n".join(chunk) + ";",
            f"INSERT INTO uskoci_lab.replay_progress(stage,source_sha256) VALUES ({index},'{source_sha}');",
            "COMMIT;",
        )) + "\n"
        parse_sql(sql)
        path = output / f"{index:02d}_baseline.sql"
        path.write_text(sql, encoding="utf-8", newline="\n")
        files.append({"name": path.name, "sha256": sha(path.read_bytes()), "bytes": path.stat().st_size,
                      "statement_count": len(chunk)})
    manifest = {"status": "STAGED_NOT_APPLIED", "target_project_ref": LAB_REF,
                "source_sha256": source_sha, "source_statement_count": len(statements), "files": files}
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"stages": len(chunks), "max_bytes": max(item["bytes"] for item in files),
                      "source_sha256": source_sha, "output": str(output)}))


if __name__ == "__main__":
    main()
