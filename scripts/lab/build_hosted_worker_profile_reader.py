"""Build source-pinned forward/rollback LAB SQL for the owned Worker reader."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path

from pglast import parse_sql


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "scripts/sql/worker_profile_edit_reader_v2_20261211.candidate.sql"
SOURCE_SHA = "f1dbb184f5afc8c38ee2a77bd111c0ae1e5043bcaabf427931b1f571e7e58db3"
ORIGINAL = ROOT / "supabase/schema/current/public.rpc_get_worker_profile_for_edit__0194fdc633910d34.sql"
ORIGINAL_SHA = "ab5d1537d201ea339fd8ab1293abbdd6ceba8adf1456fc19004f442b111ec56a"
OUT = ROOT.parent / "USKOCI-DEV-REFERENCE-20261211/generated"
OLD_MD5 = "a27cfc32b0a44e2587092833b73012a2"
NEW_MD5 = "8488ae4d6b02668f586f816a42bd8922"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reverse", action="store_true")
    args = parser.parse_args()
    path = ORIGINAL if args.reverse else SOURCE
    expected_sha = ORIGINAL_SHA if args.reverse else SOURCE_SHA
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == expected_sha
    if args.reverse and not NEW_MD5:
        raise SystemExit("Forward LAB readback required before generating rollback")
    pre_md5 = NEW_MD5 if args.reverse else OLD_MD5
    post_md5 = OLD_MD5 if args.reverse else None
    ddl = raw.decode("utf-8-sig").strip()
    if not ddl.endswith(";"):
        ddl += ";"
    shape_check = ("position('private.worker_capacity_document' in body) = 0"
                   if args.reverse else
                   "position('private.worker_capacity_document' in body) > 0")
    sql = f"""BEGIN;
SET LOCAL statement_timeout='30s';
SET LOCAL lock_timeout='5s';
DO $lab$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS (SELECT 1 FROM auth.users)
  OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
  OR md5(pg_get_functiondef('public.rpc_get_worker_profile_for_edit()'::regprocedure))
       IS DISTINCT FROM '{pre_md5}'
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
 THEN RAISE EXCEPTION 'LAB_WORKER_READER_WRONG_TARGET_OR_PREIMAGE'; END IF;
END $lab$;
{ddl}
DO $post$ DECLARE body text; BEGIN
 body := pg_get_functiondef('public.rpc_get_worker_profile_for_edit()'::regprocedure);
 IF {shape_check}
  {"OR position('''team_capacity''' in body) > 0" if not args.reverse else ''}
  {"OR position('''vehicles''' in body) > 0" if not args.reverse else ''}
  {"OR position('''tools''' in body) > 0" if not args.reverse else ''}
  {"OR position('''licenses''' in body) > 0" if not args.reverse else ''}
  OR NOT EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid='public.rpc_get_worker_profile_for_edit()'::regprocedure
      AND p.prosecdef AND p.provolatile='s' AND pg_get_userbyid(p.proowner)='postgres')
  {f"OR md5(body) IS DISTINCT FROM '{post_md5}'" if post_md5 else ''}
 THEN RAISE EXCEPTION 'LAB_WORKER_READER_POSTFLIGHT'; END IF;
END $post$;
COMMIT;
"""
    assert len(parse_sql(sql)) == 7
    OUT.mkdir(parents=True, exist_ok=True)
    out = OUT / ("hosted_lab_worker_profile_reader_rollback.sql" if args.reverse else "hosted_lab_worker_profile_reader.sql")
    out.write_text(sql, encoding="utf-8", newline="\n")
    print(f"sql_sha256={hashlib.sha256(sql.encode()).hexdigest()} output={out}")


if __name__ == "__main__":
    main()
