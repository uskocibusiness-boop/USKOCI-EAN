"""Emit the existing labx schema export as a read-only catalog query.

Unlike dev_schema_export_fn.sql this does not create a function on DEV or LAB.
Run the emitted SQL only against a project whose identity was verified separately.
The result contains schema metadata and routine definitions, not table rows.
"""

from pathlib import Path
import re
import sys


SOURCE = Path(__file__).with_name("labx_export.sql")
BODY = re.search(
    r"RETURN (jsonb_build_object\([\s\S]*?\n \));\s*END",
    SOURCE.read_text(encoding="utf-8"),
)
if BODY is None:
    raise SystemExit("Cannot find the schema export expression")

expression = BODY.group(1)
namespace_reference = "ANY(ns)"
if expression.count(namespace_reference) < 4:
    raise SystemExit("Unexpected namespace references in schema export")
expression = expression.replace(
    namespace_reference,
    "ANY(ARRAY(SELECT oid FROM pg_namespace "
    "WHERE nspname IN ('public','private','rls_private')))",
)

sys.stdout.write(
    "BEGIN TRANSACTION READ ONLY;\n"
    "SET LOCAL statement_timeout = '60s';\n"
    "SELECT " + expression + " AS schema_export;\n"
    "ROLLBACK;\n"
)
