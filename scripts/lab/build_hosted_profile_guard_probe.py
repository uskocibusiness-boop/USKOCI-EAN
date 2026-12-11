"""Make the exact, source-pinned LAB probe for the broken profile bootstrap guard."""

from __future__ import annotations

import hashlib
import argparse
from pathlib import Path

from pglast import split, parse_sql


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "scripts/sql/guard_profile_signup_v2_20261211.candidate.sql"
SOURCE_SHA = "c0ceae5817fe8c3d42cb955c9543b731521eb8dddfe4ed26c060d4556c2b6b37"
OUT = ROOT.parent / "USKOCI-DEV-REFERENCE-20261211/generated/hosted_lab_profile_guard_signup.sql"
ORIGINAL = ROOT / "supabase/schema/current/private.guard_profile_write__348f7b38b081c1a1.sql"
ORIGINAL_SHA = "bd6ef8ecd90283083cbab47bd30243c4ae7bb2c862f8b17dcf60ca7410f6bf69"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reverse", action="store_true")
    args = parser.parse_args()
    if args.reverse:
        original = ORIGINAL.read_bytes()
        assert hashlib.sha256(original).hexdigest() == ORIGINAL_SHA
        ddl = original.decode("utf-8-sig").strip() + ";"
        sql = """BEGIN;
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
  OR md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
      IS DISTINCT FROM 'cd040e6e6282cdaa99971867f66c494f'
  OR position('validate_need_v2_fact' in
       pg_get_functiondef('private.guard_profile_write()'::regprocedure)) > 0
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.closure_source_digest_v5() IS DISTINCT FROM
      'a0135c6a1683f09fa4ab840010813d69c7773e131480cdd9eb368f7995ea1a75'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM
      '673509805dcdb42392d729f96ba5be6fffe2e25b2534227cf8846555a3e9db59'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM
      '6ea37972d4590caf1c06b3a3fffd48e9e9dafcb1756ac18f6fd272e9c7b53a2a'
 THEN RAISE EXCEPTION 'LAB_PROFILE_GUARD_ROLLBACK_WRONG_TARGET'; END IF;
END $lab$;
""" + ddl + """
DO $post$ BEGIN
 IF md5(pg_get_functiondef('private.guard_profile_write()'::regprocedure))
    IS DISTINCT FROM 'acd34f3abcf44d62a643f304ed97d7bb'
 THEN RAISE EXCEPTION 'LAB_PROFILE_GUARD_ROLLBACK_FAILED'; END IF;
END $post$;
COMMIT;
"""
        assert len(parse_sql(sql)) == 7
        out = OUT.with_name("hosted_lab_profile_guard_signup_rollback.sql")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(sql, encoding="utf-8", newline="\n")
        print(f"sql_sha256={hashlib.sha256(sql.encode()).hexdigest()} output={out}")
        return
    raw = SOURCE.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SOURCE_SHA
    statements = list(split(raw.decode("utf-8")))
    assert len(statements) == 6
    assert "GUARD_PROFILE_SIGNUP_SOURCE_ONLY" in statements[0]
    assert statements[1].upper() == "BEGIN" and statements[-1].upper() == "COMMIT"
    guard = """DO $lab$ BEGIN
 IF current_user <> 'postgres' OR current_database() <> 'postgres'
  OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
       WHERE project_ref='fvyqqudqvizjrxaflhex'
         AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR EXISTS (SELECT 1 FROM auth.users)
  OR EXISTS (SELECT 1 FROM storage.objects)
  OR EXISTS (SELECT 1 FROM cron.job WHERE active)
  OR EXISTS (SELECT 1 FROM net.http_request_queue)
  OR private.closure_source_digest_v5() IS DISTINCT FROM
       'd01e9d45ddd50a4a121c2a893983ef8d849c0c25ac7f30786ae6336774d14384'
  OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM
       '92d636202d67022442b68b73addff21b6a075f4984489814a1ce9bb95b5f5add'
  OR private.closure_schema_digest_v5_139() IS DISTINCT FROM
       'a2c8a02d236d44e578f39b4b76343de32445f2e167f725e4272817e58e11310a'
 THEN RAISE EXCEPTION 'LAB_PROFILE_GUARD_WRONG_TARGET_OR_PREIMAGE'; END IF;
END $lab$"""
    sql = ";\n\n".join((
        "BEGIN", "SET LOCAL statement_timeout='30s'", "SET LOCAL lock_timeout='5s'",
        guard, *statements[2:-1], "COMMIT",
    )) + ";\n"
    assert len(parse_sql(sql)) == 8
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(sql, encoding="utf-8", newline="\n")
    print(f"sql_sha256={hashlib.sha256(sql.encode()).hexdigest()} output={OUT}")


if __name__ == "__main__":
    main()
