"""Composition invariants; native behavioral qualification is a separate run."""
import importlib.util
import json
import unittest
from hashlib import md5
from pathlib import Path
from unittest.mock import patch

from pglast import parse_sql, split

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("runtime_build", HERE / "build.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class RuntimeCompositionTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.outputs = MODULE.build()
        cls.capture, cls.statements, cls.functions = MODULE.assemble()

    def test_complete_forward_and_native_reverse(self):
        self.assertEqual(len(self.functions), 22)
        self.assertEqual(sum(f["new"] for f in self.functions), 5)
        for name in ("forward.sql", "rollback.sql", "preflight.sql", "readback.sql", "postimage-guard.sql", "native-rollback-probe.sql"):
            parse_sql(self.outputs[name])
            transactions = [str(parse_sql(p)[0].stmt.kind) for p in split(self.outputs[name])
                            if type(parse_sql(p)[0].stmt).__name__ == "TransactionStmt"]
            self.assertEqual(len(transactions), 2, name)
        self.assertTrue(self.outputs["native-rollback-probe.sql"].rstrip().endswith("ROLLBACK;"))
        self.assertNotIn("AI04_SOURCE_ONLY_NOT_QUALIFIED", self.outputs["forward.sql"])
        self.assertNotIn("AI01_LAST_SERVICE_SOURCE_ONLY_NATIVE_QUALIFICATION_REQUIRED", self.outputs["forward.sql"])
        self.assertNotIn("DROP TABLE", self.outputs["forward.sql"])

    def test_resolved_validator_preserves_current_lab_contracts(self):
        before = next(f for f in self.capture["functions"] if f["signature"].startswith("private.taxonomy_validate_capture_v2("))
        after = next(n for _, n in self.statements if type(n).__name__ == "CreateFunctionStmt"
                     and MODULE.name_of(n) == "private.taxonomy_validate_capture_v2")
        expected = before["source"].replace(
            "IF v_count NOT BETWEEN 1 AND 200 OR jsonb_array_length(p_capture->'proposals')<>v_count THEN",
            "IF (v_count=0 AND p_purpose<>'WORKER_CAPABILITY') OR v_count>200\n  OR jsonb_array_length(p_capture->'proposals')<>v_count THEN")
        self.assertEqual(MODULE.source_of(after), expected)
        self.assertIn("v_action='REUSE_EXISTING' AND NOT", expected)
        self.assertNotIn("v_key='ostalo'", expected)

    def test_original_bodies_and_acl_restored_exactly(self):
        affected = {f["signature"].split("(")[0] for f in self.functions}
        for f in self.capture["functions"]:
            self.assertEqual(md5(f["source"].encode()).hexdigest(), f["source_md5"])
            self.assertEqual(md5(f["definition"].encode()).hexdigest(), f["definition_md5"])
            for output in ("forward.sql", "rollback.sql"):
                self.assertIn(f["acl"], self.outputs[output])
                self.assertIn(f["definition_md5"], self.outputs[output])
            if f["signature"].split("(")[0] in affected:
                self.assertIn(f["definition"].rstrip(), self.outputs["rollback.sql"])
        self.assertIn(self.capture["source_digest"], self.outputs["rollback.sql"])

    def test_shared_guards_and_privacy_are_not_reactivated(self):
        manifest = json.loads(self.outputs["manifest.json"])
        self.assertEqual(manifest["r10_qualification"], "NOT_ACTIVATED")
        self.assertIn("public.rpc_list_need_candidates(uuid)", manifest["preserved_functions"])
        self.assertIn("public.rpc_claim_push_transport(text)", manifest["preserved_functions"])
        self.assertIn("private.ai_confirmed_pin_pending", self.outputs["forward.sql"])
        self.assertIn("private.ai_confirmed_pin_results", self.outputs["forward.sql"])
        self.assertIn("private.retention_ai_source_ready() IS TRUE", self.outputs["forward.sql"])
        self.assertNotIn("INSERT INTO private.closure", self.outputs["forward.sql"])
        self.assertNotIn("DISABLE TRIGGER", self.outputs["forward.sql"])

    def test_r10_inventory_seals_all_new_producers_without_readiness_forgery(self):
        after = next(n for _, n in self.statements if type(n).__name__ == "CreateFunctionStmt"
                     and MODULE.name_of(n) == "private.closure_erasure_program_digest_v5")
        body = MODULE.source_of(after)
        for f in self.functions:
            if f["signature"] in ("private.retention_ai_source_ready()", "private.closure_erasure_program_digest_v5()"):
                continue
            self.assertIn(''.join(f["signature"].split()), ''.join(body.split()))
        self.assertIn("where not exists(select 1 from extra_required where oid is null)", body)

    def test_changed_pin_source_refuses_generation(self):
        path = "scripts/sql/ai04_confirmed_pin_durable_result_20261211.candidate.sql"
        with patch.dict(MODULE.INPUTS, {path: "0" * 64}):
            with self.assertRaisesRegex(ValueError, "Reviewed source changed"):
                MODULE.build()

    def test_native_full_metadata_is_sealed_without_changing_application_definitions(self):
        native = MODULE.native_postimage()
        self.assertEqual(len(native["new_function_definitions"]), 5)
        for f in self.functions:
            self.assertRegex(f["definition_md5"], r"^[0-9a-f]{32}$")
            if f["new"]:
                self.assertIn(f["definition_md5"], self.outputs["postimage-guard.sql"])
        for output in ("forward.sql", "rollback.sql", "readback.sql", "postimage-guard.sql"):
            self.assertIn(native["pin_surface_digest"], self.outputs[output])
            self.assertIn("LAB_RUNTIME_PIN_FULL_SURFACE_DRIFT", self.outputs[output])
        with patch.dict(MODULE.INPUTS, {"scripts/lab/runtime-20261211/native-installed-readback.json": "0" * 64}):
            with self.assertRaisesRegex(ValueError, "Reviewed source changed"):
                MODULE.build()


if __name__ == "__main__":
    unittest.main()
